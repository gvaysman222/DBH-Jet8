using System;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Collections.Generic;

namespace Jet8 {
static class Pack {
    static int Main(string[] args){
        try{
            var root=Directory.GetParent(AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\')).FullName;
            string priv=Core.Join(root,".private/release.dpapi"),pub=Core.Join(root,"src/public.xml");
            using(var rsa=Core.Key()){
                if(args.Length==1&&args[0]=="key"){
                    if(File.Exists(pub)){Console.WriteLine("Existing trust root");return 0;}
                    Core.Check(!File.Exists(priv),"Refusing to overwrite key");
                    Directory.CreateDirectory(Path.GetDirectoryName(priv));
                    File.WriteAllBytes(priv,ProtectedData.Protect(rsa.ExportCspBlob(true),null,DataProtectionScope.CurrentUser));
                    File.WriteAllText(pub,rsa.ToXmlString(false),Core.Utf);
                    Console.WriteLine("Created local Windows DPAPI key.");return 0;
                }
                Core.Check(args.Length>=3,"Jet8-Pack.exe 1.0.0 <Jet8 directory> <game root> [--loader]");
                string v=args[0],source=Path.GetFullPath(args[1]).TrimEnd('\\'),game=Path.GetFullPath(args[2]);
                Core.Check(Regex.IsMatch(v,@"\A\d+\.\d+\.\d+(\.\d+)?\z"),"Version: 1.0.0");
                Version.Parse(v);
                rsa.ImportCspBlob(ProtectedData.Unprotect(File.ReadAllBytes(priv),null,DataProtectionScope.CurrentUser));
                Core.Check(rsa.ToXmlString(false)==File.ReadAllText(pub).Trim(),"Key mismatch");
                string gameHash=Core.GameHash(game),bin=Core.Bin(game);
                var rows=Core.Inventory(source);
                if(args.Contains("--loader")){
                    foreach(string n in Core.LoaderFiles){
                        var file=Core.Join(bin,n);
                        string hash=Core.Hash(file);
                        if(n=="ue4ss/UE4SS.dll")Core.Check(hash==Core.UE,"UE4SS mismatch");
                        if(n=="dwmapi.dll.Jet8-off")Core.Check(hash==Core.Proxy,"Proxy mismatch");
                        if(n=="ue4ss/Mods/mods.txt")Core.Check(File.ReadAllLines(file).Where(x=>x.Trim().Length>0).All(x=>Regex.IsMatch(x,@"^\s*(Jet8\s*:\s*1|Jet8Diagnostics\s*:\s*0)\s*$")),"Unexpected mods.txt");
                        rows.Add("Loader/"+n,hash);
                    }
                }
                byte[] manifest=Core.Utf.GetBytes("JET8/1\n"+v+"\n"+gameHash+"\n"+Core.List(rows));
                byte[] signature=rsa.SignData(manifest,"SHA256");
                string folder=Core.Join(Environment.GetEnvironmentVariable("JET8_OUTPUT")??Core.Join(root,"release"),"v"+v);
                Directory.CreateDirectory(folder);
                string target=Core.Join(folder,Core.Package),tmp=target+".tmp";
                Core.Check(!File.Exists(target),"Release already exists. Increment version.");
                try{
                    using(var z=ZipFile.Open(tmp,ZipArchiveMode.Create)){
                        foreach(var item in rows){
                            string path=item.Key.StartsWith("Jet8/")?Core.Join(source,item.Key.Substring(5)):Core.Join(bin,item.Key.Substring(7));
                            z.CreateEntryFromFile(path,item.Key,CompressionLevel.Optimal);
                        }
                        using(var f=z.CreateEntry("manifest.txt").Open())f.Write(manifest,0,manifest.Length);
                        using(var f=z.CreateEntry("manifest.sig").Open())f.Write(signature,0,signature.Length);
                    }
                    string verify=Core.Join(folder,"verify-"+Guid.NewGuid().ToString("N"));
                    try{Release.Extract(tmp,verify,gameHash,s=>{});}
                    finally{if(Directory.Exists(verify))Directory.Delete(verify,true);}
                    File.Move(tmp,target);
                }finally{if(File.Exists(tmp))File.Delete(tmp);}
                Console.WriteLine(target+"\nBuild ID "+Core.Fingerprint(gameHash,rows));
            }
            return 0;
        }catch(Exception e){Console.Error.WriteLine(e.Message);return 1;}
    }
}
}
