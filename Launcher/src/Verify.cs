using System;
using System.Security.Cryptography;
using System.IO;
using System.IO.Compression;
using System.Reflection;
namespace Jet8 {
internal static class Verify {
    static void Put(string path,string text){
        Directory.CreateDirectory(Path.GetDirectoryName(path));File.WriteAllText(path,text,Core.Utf);
    }
    static void Entry(ZipArchive z,string key,byte[] bytes){
        using(var f=z.CreateEntry(key).Open())f.Write(bytes,0,bytes.Length);
    }
    static bool Sync(Install install,string version,byte[] zip,int expected){
        int count=0;
        Action<string,Action<Stream,long>> mock=(key,read)=>{
            var bytes=key=="stable.txt"?Core.Utf.GetBytes(version+" 1 "+Core.Hash(zip)):zip;
            if(bytes==zip)count++;
            using(var input=new MemoryStream(bytes))read(input,bytes.Length);
        };
        var method=typeof(Install).GetMethod("UpdateCore",BindingFlags.Instance|BindingFlags.NonPublic);
        bool result=(bool)method.Invoke(install,new object[]{new Action<string>(s=>{}),true,mock});
        Core.Check(count==expected,"unexpected archive fetch");
        return result;
    }
    static int Main(){
        try{
            string root=AppDomain.CurrentDomain.BaseDirectory;
            string home=Core.Join(root,Guid.NewGuid().ToString("N"));
            string game=Core.Join(home,"FakeGame"),bin=Core.Bin(game);
            string mod=Core.Join(bin,"ue4ss/Mods/Jet8");
            Put(Core.Join(bin,Core.Shipping),"game");
            Put(Core.Join(bin,"dwmapi.dll.Jet8-off"),"");
            Put(Core.Join(bin,"ue4ss/UE4SS.dll"),"");
            Put(Core.Join(bin,"ue4ss/Mods/mods.txt"),"Jet8 : 1");
            const string repo="gvaysman222/DBH-Jet8";
            var empty=new Install(game);
            Core.Check(empty.AllowsStartup(true,repo)&&!empty.AllowsStartup(false,repo)&&!empty.AllowsStartup(true,""),"first start");
            Console.WriteLine("PASS automatic first start, user opt-out");
            Put(Core.Join(mod,"Scripts/main.lua"),"old");
            Put(Core.Join(mod,"state/world.txt"),"saved");
            var x=new Install(game);
            Core.Check(x.Protected&&!x.AllowsStartup(true,repo)&&!x.Update("invalid",s=>{},true),"protect author");
            Console.WriteLine("PASS no network for unmanaged local version");
            using(var k=Core.Key()){
                string key=Core.Join(root,@"..\..\.private\release.dpapi");
                k.ImportCspBlob(ProtectedData.Unprotect(File.ReadAllBytes(key),null,DataProtectionScope.CurrentUser));
                var doc=Core.Utf.GetBytes("JET8/1\n1.1.0\n"+x.GameHash+"\n"+Core.Hash(Core.Utf.GetBytes("new"))+" Jet8/Scripts/main.lua\n");
                foreach(string test in new[]{"broken-signature","altered","good"}){
                    var sig=k.SignData(doc,"SHA256");
                    string zip=Core.Join(home,test+".zip");
                    if(test=="broken-signature")sig[0]^=7;
                    using(var z=ZipFile.Open(zip,ZipArchiveMode.Create)){
                        Entry(z,"manifest.txt",doc);Entry(z,"manifest.sig",sig);
                        Entry(z,"Jet8/Scripts/main.lua",Core.Utf.GetBytes(test=="altered"?"bad":"new"));
                    }
                    bool ok=true;
                    try{x.Apply(zip,false,null,s=>{});} catch(InvalidDataException){ok=false;}
                    Core.Check(ok==(test=="good"),test);
                    Core.Check(File.ReadAllText(Core.Join(mod,"Scripts/main.lua"))==(ok?"new":"old"),"atomic");
                    Console.WriteLine("PASS "+test);
                }
                Put(Core.Join(mod,"state/world.txt"),"latest");
                var y=new Install(game);
                Core.Check(y.Valid&&x.ID!=y.ID&&y.HasBackup,"digest");
                var payload=File.ReadAllBytes(Core.Join(home,"good.zip"));
                var cache=Core.Join(game,"Jet8/Downloads/"+Core.Package);
                int backups=Directory.GetDirectories(y.Home,"save-*").Length;
                Core.Check(!Sync(y,"1.1.0",payload,1)&&y.CachedOnly&&Core.Hash(cache)==Core.Hash(payload),"current release cache");
                Core.Check(!Sync(y,"1.1.0",payload,0)&&!y.CachedOnly&&Directory.GetDirectories(y.Home,"save-*").Length==backups,"no reinstall");
                Core.Check(File.ReadAllText(Core.Join(mod,"state/world.txt"))=="latest","cache touched state");
                Console.WriteLine("PASS same-version cache filled once, no reinstall or state changes");
                Core.Check(y.AllowsStartup(true,repo),"managed update");
                Put(Core.Join(mod,"Scripts/main.lua"),"edited");
                Core.Check(!new Install(game).AllowsStartup(true,repo),"modified release protection");
                Put(Core.Join(mod,"Scripts/main.lua"),"new");
                Console.WriteLine("PASS managed automatic update and modified release protection");
                y.Apply(null,true,null,s=>{});
                Core.Check(new Install(game).ID==x.ID&&File.ReadAllText(Core.Join(mod,"state/world.txt"))=="latest","rollback");
                Console.WriteLine("PASS rollback, state, digest");
                var game2=Core.Join(home,"CacheCheck");var bin2=Core.Bin(game2);
                Put(Core.Join(bin2,Core.Shipping),"game");
                Put(Core.Join(bin2,"dwmapi.dll.Jet8-off"),"");
                Put(Core.Join(bin2,"ue4ss/UE4SS.dll"),"");
                Put(Core.Join(bin2,"ue4ss/Mods/mods.txt"),"Jet8 : 1");
                Core.Check(Sync(new Install(game2),"1.1.0",payload,1),"initial update");
                var doc2=Core.Utf.GetBytes(Core.Utf.GetString(doc).Replace("1.1.0","1.2.0"));
                var zip2=Core.Join(home,"upgrade.zip");
                using(var z=ZipFile.Open(zip2,ZipArchiveMode.Create)){
                    Entry(z,"manifest.txt",doc2);Entry(z,"manifest.sig",k.SignData(doc2,"SHA256"));
                    Entry(z,"Jet8/Scripts/main.lua",Core.Utf.GetBytes("new"));
                }
                var next=File.ReadAllBytes(zip2);
                Core.Check(Sync(new Install(game2),"1.2.0",next,1),"update");
                var dir=Core.Join(game2,"Jet8/Downloads");
                Core.Check(Directory.GetFiles(dir).Length==1&&Core.Hash(Core.Join(dir,Core.Package))==Core.Hash(next),"latest package only");
                Console.WriteLine("PASS verified cache replacement after upgrade");
            }
            Directory.Delete(home,true);
            return 0;
        }catch(Exception e){Console.WriteLine(e);return 1;}
    }
}
}
