using System;
using System.Security.Cryptography;
using System.IO;
using System.IO.Compression;
namespace Jet8 {
internal static class Verify {
    static void Put(string path,string text){
        Directory.CreateDirectory(Path.GetDirectoryName(path));File.WriteAllText(path,text,Core.Utf);
    }
    static void Entry(ZipArchive z,string key,byte[] bytes){
        using(var f=z.CreateEntry(key).Open())f.Write(bytes,0,bytes.Length);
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
                    try{x.Apply(zip,false,new Version(1,1,0),s=>{});} catch(InvalidDataException){ok=false;}
                    Core.Check(ok==(test=="good"),test);
                    Core.Check(File.ReadAllText(Core.Join(mod,"Scripts/main.lua"))==(ok?"new":"old"),"atomic");
                    Console.WriteLine("PASS "+test);
                }
                Put(Core.Join(mod,"state/world.txt"),"latest");
                var y=new Install(game);
                Core.Check(y.Valid&&x.ID!=y.ID&&y.HasBackup,"digest");
                Core.Check(y.AllowsStartup(true,repo),"managed update");
                Put(Core.Join(mod,"Scripts/main.lua"),"edited");
                Core.Check(!new Install(game).AllowsStartup(true,repo),"modified release protection");
                Put(Core.Join(mod,"Scripts/main.lua"),"new");
                Console.WriteLine("PASS managed automatic update and modified release protection");
                y.Apply(null,true,null,s=>{});
                Core.Check(new Install(game).ID==x.ID&&File.ReadAllText(Core.Join(mod,"state/world.txt"))=="latest","rollback");
                Console.WriteLine("PASS rollback, state, digest");
            }
            Directory.Delete(home,true);
            return 0;
        }catch(Exception e){Console.WriteLine(e);return 1;}
    }
}
}
