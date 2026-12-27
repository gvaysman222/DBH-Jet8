// Integration harness. Invokes the exact launcher assembly without opening its UI.
using System;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Security.Cryptography;
using System.Collections.Generic;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;

namespace Jet8Checks {
static class Latest {
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
    static extern bool CreateHardLink(string name,string target,IntPtr reserved);
    static object Invoke(Type t,object o,string name,params object[] args){
        return t.GetMethod(name,BindingFlags.Instance|BindingFlags.Public).Invoke(o,args);
    }
    static void Require(bool condition,string message){
        if(!condition)throw new InvalidDataException(message);
    }
    static bool Clean(string s){
        foreach(var secret in new[]{"git","gvaysman222","dbh-jet8","http:","https:","updates/","stable.txt","Jet8-Windows.zip","\\","Jet8Sandbox-"})
            if(s.IndexOf(secret,StringComparison.OrdinalIgnoreCase)>=0)return false;
        return true;
    }
    static void Say(string message){
        Require(Clean(message),"Untrusted output");
        Console.WriteLine(message);
    }
    static string Hash(byte[] bytes){
        using(var sha=SHA256.Create())return BitConverter.ToString(sha.ComputeHash(bytes)).Replace("-","").ToLowerInvariant();
    }
    static byte[] Unsigned(){
        using(var mem=new MemoryStream()){
            using(var z=new ZipArchive(mem,ZipArchiveMode.Create,true)){
                using(var s=z.CreateEntry("manifest.txt").Open()){s.WriteByte(1);}
                using(var s=z.CreateEntry("manifest.sig").Open()){s.Write(new byte[384],0,384);}
            }
            return mem.ToArray();
        }
    }
    static void Offline(Type type,object parent,string bin){
        var method=type.GetMethod("UpdateCore",BindingFlags.NonPublic|BindingFlags.Instance);
        Require(method!=null,"Missing updater");
        byte[] zip=Unsigned();
        string hash=Hash(zip);
        int checks=0;
        // A successful checksum must reach the actual embedded key verifier.
        Action<string,int,string> run=(line,count,outcome)=>{
            var stages=new List<string>();
            int calls=0;
            Action<string,Action<Stream,long>> mock=(name,consume)=>{
                if(calls++==0){
                    Require(name=="stable.txt","Bad marker");
                    var b=Encoding.UTF8.GetBytes(line);
                    using(var m=new MemoryStream(b))consume(m,b.Length);
                    return;
                }
                int part=calls-1;
                Require(name=="v1.2.3/Jet8-Windows.zip."+part.ToString("D3"),"Bad part");
                if(outcome=="transport")throw new WebException("https://raw.githubusercontent.com/ leak");
                if(outcome=="io")throw new IOException("C:\\Jet8Sandbox-secret");
                int a=(part-1)*zip.Length/count,n=part*zip.Length/count-a;
                using(var m=new MemoryStream(zip,a,n,false)){
                    long length=outcome=="oversized"?33554433L:outcome=="short"?n+1:outcome=="missing"?0:-1;
                    consume(m,length);
                }
            };
            Action<string> progress=s=>{Require(Clean(s),"Untrusted progress");stages.Add(s);};
            string failure=null;
            try{
                object result=method.Invoke(parent,new object[]{progress,true,mock});
                Require(!(bool)result,"Unexpected install");
            }catch(TargetInvocationException e){
                failure=e.GetBaseException().Message;
                Require(Clean(failure),"Source or temporary path disclosed");
            }
            Require((failure==null)==(outcome=="current"),"Wrong result");
            Require(calls==count+1,"Unexpected number of requests");
            Require(stages.Exists(s=>s.Contains("подпись"))==(outcome=="signature"),"Signature stage mismatch");
            if(outcome=="signature")Require(failure.IndexOf("подпис",StringComparison.OrdinalIgnoreCase)>=0,"Unsigned install reached setup");
            if(outcome=="hash")Require(failure.Contains("целостности"),"Missing checksum verification");
            Require(!Directory.Exists(Path.Combine(bin,@"ue4ss\Mods\Jet8")),"Modified install");
            checks++;
        };
        foreach(string invalid in new[]{"v1.2.3 1 ","1.2.3 0 ","1.2.3 33 ","1.2.3 01 ","1.2.3  1 ","1.2 1 ",
            "../1.2.3 1 ","1.2.3\t1 ","1.2.3 1\n","1.2.3 1 F","1.02.3 1 ","4000000000.1.1 1 "})
            run(invalid+hash,0,"bad");
        run("1.2.3 1 "+hash+"\nextra",0,"bad");
        run("0.0.0 1 "+hash+"\r\n",0,"current");
        run("1.2.3 1 "+new string('a',64),1,"hash");
        foreach(string failure in new[]{"transport","io","oversized","short","missing"})
            run("1.2.3 1 "+hash,1,failure);
        foreach(int chunks in new[]{1,2,10,32})
            run("1.2.3 "+chunks+" "+hash+"\n",chunks,"signature");
        Console.WriteLine("PASS isolated update checks: "+checks);
        string game=(string)type.GetField("Game").GetValue(parent);
        string cache=Path.Combine(game,@"Jet8\Downloads");
        Require(Directory.Exists(cache)&&Directory.GetFiles(cache).Length==0,"Orphaned download file");
        string occupied=Path.Combine(cache,"Jet8-Windows.zip");
        string foreign=Path.Combine(cache,"other.part");
        File.WriteAllText(occupied,"user archive");
        File.WriteAllText(foreign,"foreign download");
        run("1.2.3 1 "+hash,0,"occupied");
        Require(File.ReadAllText(occupied)=="user archive"&&File.ReadAllText(foreign)=="foreign download","Overwrote foreign file");
        File.Delete(occupied);File.Delete(foreign);
        Console.WriteLine("PASS separate game cache, incomplete cleanup and foreign files.");
    }
    static void Libraries(Type type,string home,string game,string file){
        string root=Path.Combine(home,"Steam"),lib=Path.Combine(home,"Библиотека 2");
        string apps=Path.Combine(lib,"steamapps");
        string actual=Path.Combine(apps,@"common\Custom DBH");
        string folder=Path.Combine(actual,@"DriveBeyondHorizons\Binaries\Win64");
        string vdf=Path.Combine(root,@"steamapps\libraryfolders.vdf");
        Directory.CreateDirectory(Path.GetDirectoryName(vdf));
        Directory.CreateDirectory(folder);
        File.WriteAllText(Path.Combine(folder,file),"mock");
        File.WriteAllText(Path.Combine(apps,"appmanifest_2625420.acf"),"\"AppState\" { \"appid\" \"2625420\" \"installdir\" \"Custom DBH\" }");
        var locate=type.GetMethod("Locate",BindingFlags.Static|BindingFlags.NonPublic);
        Func<string,string> find=saved=>(string)locate.Invoke(null,new object[]{saved,new string[0],new[]{root}});
        Require(find("")=="","Unexpected fallback");
        string escaped=lib.Replace("\\","\\\\");
        File.WriteAllText(vdf,"\"libraryfolders\" {\"2\" {\"path\" \""+escaped+"\"}}");
        Require(find(game)==game&&find("Z:\\RemovedGame")==actual,"Saved path or modern library");
        File.WriteAllText(vdf,"\"LibraryFolders\"\n{\n\"1\" \""+escaped+"\"\n}");
        Require(find("bad:dir")==actual,"Legacy Steam library");
        Require((string)locate.Invoke(null,new object[]{"",new[]{actual},new string[0]})==actual,"Registry folder");
        Console.WriteLine("PASS registered folder, current and legacy Steam libraries, stale selection.");
    }
    static void Journal(Type type,string home,string game,string exe,object install){
        var t=type.Assembly.GetType("Jet8.LauncherLog",true);
        Func<object> start=()=>Activator.CreateInstance(t,true);
        Action<object,string> select=(log,path)=>Invoke(t,log,"Select",path,true,false);
        Func<string,string> make=name=>{
            string path=Path.Combine(home,name);
            string bin=Path.Combine(path,@"DriveBeyondHorizons\Binaries\Win64");
            Directory.CreateDirectory(bin);
            File.WriteAllText(Path.Combine(bin,exe),"test");
            return path;
        };
        string output=Path.Combine(game,@"Jet8\launcher.log");
        string other=make("Second");
        object first=start();
        select(first,game);
        Invoke(t,first,"Action","rollback");
        Invoke(t,first,"Build",install);
        Invoke(t,first,"Progress","Загрузка v1.2.3   ·   1 из 2   ·   3 МБ");
        Invoke(t,first,"Progress",@"https://example.invalid/secret");
        Invoke(t,first,"Error",new IOException(@"C:\Users\secret\Temp"));
        select(first,other);
        Invoke(t,first,"Action","vanilla");
        select(first,game);
        Invoke(t,first,"Action","play");
        string original=File.ReadAllText(output,new UTF8Encoding(false,true));
        Require(original.Contains("откат")&&original.Contains("Запуск с модами")&&original.Contains("3 МБ")&&
                original.Contains("Ошибка.")&&!original.Contains("secret")&&Clean(original),"Log events or sanitization");
        Require(File.ReadAllText(Path.Combine(other,@"Jet8\launcher.log")).Contains("Обычный запуск"),"Directory switch");
        var second=start();
        select(second,game);
        Invoke(t,second,"Action","compare");
        string current=File.ReadAllText(output);
        Require(!current.Contains("откат")&&!current.Contains("3 МБ")&&current.Contains("сверка")&&
            current.Contains(type.Assembly.GetName().Version.ToString(3)),"Log rotation");
        Invoke(t,first,"Action","rollback");
        Require(File.ReadAllText(output)==current,"Old session changed log");
        using(var locked=new FileStream(output,FileMode.Open,FileAccess.Read,FileShare.None)){
            select(start(),game);
            Invoke(t,second,"Action","close");
        }
        Require(File.ReadAllText(output)==current,"Locked log changed");
        string linked=Path.Combine(home,"outside.log");
        if(CreateHardLink(linked,output,IntPtr.Zero)){
            select(start(),game);
            Require(File.ReadAllText(linked)==current,"Hard link changed");
            File.Delete(linked);
        }
        File.WriteAllText(output,"foreign text");
        select(start(),game);
        Invoke(t,second,"Action","close");
        Require(File.ReadAllText(output)=="foreign text","Foreign log was overwritten");
        string bad=make("Blocked");
        File.WriteAllText(Path.Combine(bad,"Jet8"),"not a folder");
        var blocked=start();
        select(blocked,bad);
        Invoke(t,blocked,"Action","play");
        Require(File.ReadAllText(Path.Combine(bad,"Jet8"))=="not a folder","Blocked log");
        Console.WriteLine("PASS two launcher sessions, per-game rotation, privacy, locked and foreign logs.");
    }
    static int Main(string[] args){
        if(args.Length!=4)return 2;
        string temp=Path.GetFullPath(Path.GetTempPath()).TrimEnd('\\')+"\\";
        string leaf="Jet8Sandbox-"+Guid.NewGuid().ToString("N");
        string home=Path.GetFullPath(Path.Combine(temp,leaf));
        Require(home.Equals(temp+leaf,StringComparison.OrdinalIgnoreCase)&&!Directory.Exists(home),"Unsafe temporary folder");
        try{
            Directory.CreateDirectory(home);
            var launcher=Assembly.Load(File.ReadAllBytes(args[0]));
            var t=launcher.GetType("Jet8.Install",true);
            string game=Path.Combine(home,"TestGame");
            string bin=Path.Combine(game,@"DriveBeyondHorizons\Binaries\Win64");
            string file="DriveBeyondHorizons-Win64-Shipping.exe";
            Directory.CreateDirectory(bin);
            if(args[3]=="dry"){
                File.WriteAllText(Path.Combine(bin,file),"fictitious file");
            }else{
                Require(args[3]=="online","Expected online or dry");
                string source=(string)t.GetMethod("Discover").Invoke(null,new object[]{args[1]});
                Require(!String.IsNullOrWhiteSpace(source),"Game not found");
                string gameExe=Path.Combine(source,@"DriveBeyondHorizons\Binaries\Win64",file);
                File.Copy(gameExe,Path.Combine(bin,file),false);
            }
            object parent=Activator.CreateInstance(t,new object[]{game});
            Libraries(t,home,game,file);
            Journal(t,home,game,file,parent);
            Require((bool)Invoke(t,parent,"AllowsStartup",true,args[2]),"First install was blocked");
            Console.WriteLine("PASS isolated startup eligibility.");
            Offline(t,parent,bin);
            if(args[3]=="dry")return 0;
            ServicePointManager.SecurityProtocol=SecurityProtocolType.Tls12;
            long last=-1;
            Action<string> progress=s=>{
                if((DateTime.UtcNow.Ticks-last)>TimeSpan.TicksPerSecond){
                    Say(s);last=DateTime.UtcNow.Ticks;
                }
            };
            Require((bool)Invoke(t,parent,"Update",args[2],progress,true),"Installation did not run");
            var installed=Activator.CreateInstance(t,new object[]{game});
            Require((bool)t.GetField("Valid").GetValue(installed)&&(bool)t.GetProperty("Signed").GetValue(installed),"Signature or inventory mismatch");
            Invoke(t,installed,"Loader");
            string zip=Path.Combine(game,@"Jet8\Downloads\Jet8-Windows.zip");
            Require(File.Exists(zip),"Missing local package");
            Require(!File.Exists(Path.Combine(bin,"dwmapi.dll"))&&File.Exists(Path.Combine(bin,"dwmapi.dll.Jet8-off")),"Proxy is active");
            Require(!Directory.Exists(Path.Combine(bin,@"ue4ss\Mods\Jet8\state"))||
                Directory.GetFileSystemEntries(Path.Combine(bin,@"ue4ss\Mods\Jet8\state")).Length==0,"Unexpected state data");
            Console.WriteLine("PASS signed install: "+t.GetField("Label").GetValue(installed));
            Console.WriteLine("Build: "+t.GetField("ID").GetValue(installed));
            Require(!(bool)Invoke(t,installed,"Update",args[2],progress,true),"Unexpected second install");
            Console.WriteLine("PASS already current, proxy disabled. Steam was not launched.");
            return 0;
        }catch(Exception error){
            var text=error.GetBaseException().Message;
            Console.Error.WriteLine(error.GetBaseException() is InvalidDataException && Clean(text)?text:"Проверка установки не пройдена.");return 1;
        }finally{
            if(Directory.Exists(home)&&Path.GetFullPath(home).Equals(temp+leaf,StringComparison.OrdinalIgnoreCase)
                &&(File.GetAttributes(home)&FileAttributes.ReparsePoint)==0){
                for(int i=0;i<10;i++){
                    try{Directory.Delete(home,true);break;}
                    catch(IOException){Thread.Sleep(300);}
                    catch(UnauthorizedAccessException){Thread.Sleep(300);}
                }
                if(Directory.Exists(home))Console.Error.WriteLine("Temporary cleanup incomplete.");
            }
        }
    }
}
}
