using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Reflection;

namespace Jet8 {
internal static class Core {
    public const string Proxy="F4477A8F19BB6E9AB1F571A1C430344AC7B81D2F9AD9A975B3135CBCD3DBA083";
    public const string UE="153FEF0C67B27CAE93B82C89A5B70429F7BCDAB6F30D49E5E0E6D1B763140543";
    public const string Shipping="DriveBeyondHorizons-Win64-Shipping.exe";
    public const string Package="Jet8-Windows.zip";
    public const long Max=1024L*1024*1024;
    public static readonly UTF8Encoding Utf=new UTF8Encoding(false,true);
    public static readonly string[] LoaderFiles={"dwmapi.dll.Jet8-off","ue4ss/UE4SS.dll","ue4ss/LICENSE","ue4ss/UE4SS-settings.ini","ue4ss/Mods/shared/UEHelpers/UEHelpers.lua","ue4ss/Mods/mods.txt"};
    public static readonly string[] Dirs={"Scripts","Cars","Audio","Platforms","Stages","Textures"};
    public static void Check(bool x,string reason){if(!x)throw new InvalidDataException(reason);}
    public static string Join(string p,string n){return Path.Combine(p,n.Replace('/','\\'));}
    public static string Hex(byte[] b){return BitConverter.ToString(b).Replace("-","");}
    public static string Hash(byte[] b){using(var h=SHA256.Create())return Hex(h.ComputeHash(b));}
    public static string Hash(string p){using(var f=File.OpenRead(p))using(var h=SHA256.Create())return Hex(h.ComputeHash(f));}
    public static string Resource(string n){
        using(var f=Assembly.GetExecutingAssembly().GetManifestResourceStream(n))
        using(var s=new StreamReader(f,Utf))return s.ReadToEnd().Trim();
    }
    public static RSACryptoServiceProvider Key(){
        var cp=new CspParameters(24){Flags=CspProviderFlags.CreateEphemeralKey};
        return new RSACryptoServiceProvider(3072,cp){PersistKeyInCsp=false};
    }
    public static void Verify(byte[] doc,byte[] sig){
        using(var rsa=Key()){
            rsa.FromXmlString(Resource("public.xml"));
            Check(rsa.PublicOnly && rsa.KeySize>=3072 && rsa.VerifyData(doc,"SHA256",sig),"Подпись пакета недействительна.");
        }
    }
    public static void Safe(string key) {
        Check(key.Length<180 && key.Split('/').All(x=>Regex.IsMatch(x,@"\A[A-Za-z0-9_][A-Za-z0-9_.-]*\z") && !x.EndsWith(".") &&
            !Regex.IsMatch(x,@"^(CON|AUX|NUL|PRN|COM[1-9]|LPT[1-9])(\.|$)",RegexOptions.IgnoreCase)),"Недопустимый путь в архиве.");
        Check((key.StartsWith("Jet8/") && (Dirs.Any(d=>key.StartsWith("Jet8/"+d+"/")) || key=="Jet8/Jet8.glb" || key=="Jet8/CREDITS.md" || key=="Jet8/TEST-RU.md"))
            || LoaderFiles.Contains(key.Substring(Math.Min(7,key.Length))) && key.StartsWith("Loader/"),"Файл вне разрешённых папок.");
    }
    public static void Ordinary(string path) {
        if((File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0)
            throw new IOException("Обнаружена ссылка. Проверьте путь "+path);
    }
    public static IEnumerable<string> Files(string path){
        Ordinary(path);
        foreach(string item in Directory.GetFiles(path)){Ordinary(item);yield return item;}
        foreach(string dir in Directory.GetDirectories(path))
            foreach(string item in Files(dir))yield return item;
    }
    public static SortedDictionary<string,string> Inventory(string path) {
        var rows=new SortedDictionary<string,string>(StringComparer.Ordinal);
        foreach(string dir in Dirs){
            var sub=Join(path,dir);
            if(!Directory.Exists(sub))continue;
            foreach(string f in Files(sub)){
                var name="Jet8/"+f.Substring(path.Length+1).Replace('\\','/');
                Safe(name);rows.Add(name,Hash(f));
            }
        }
        foreach(string file in new[]{"Jet8.glb","CREDITS.md","TEST-RU.md"}){
            string p=Join(path,file); if(File.Exists(p)){Ordinary(p);rows.Add("Jet8/"+file,Hash(p));}
        }
        Check(rows.ContainsKey("Jet8/Scripts/main.lua"),"Не найден Scripts/main.lua.");
        return rows;
    }
    public static string List(IEnumerable<KeyValuePair<string,string>> rows){
        return string.Concat(rows.Select(k=>k.Value+" "+k.Key+"\n"));
    }
    public static string Fingerprint(string game, IEnumerable<KeyValuePair<string,string>> rows) {
        var files=rows.Where(r=>r.Key.StartsWith("Jet8/")&&!r.Key.EndsWith(".md"));
        return Hash(Utf.GetBytes(game+"\n"+UE+"\n"+List(files)));
    }
    public static string Bin(string dir){return Join(dir,"DriveBeyondHorizons/Binaries/Win64");}
    public static string GameHash(string dir){return Hash(Join(Bin(dir),Shipping));}
    public static void CopyTree(string source,string target){
        Directory.CreateDirectory(target);
        if(!Directory.Exists(source))return;
        foreach(string f in Files(source)){
            var dest=Join(target,f.Substring(source.Length+1));Directory.CreateDirectory(Path.GetDirectoryName(dest)); File.Copy(f,dest,true);
        }
    }
}
internal sealed class Release {
    public Version Version; public string Game; public byte[] Doc,Sig;
    public readonly SortedDictionary<string,string> Rows=new SortedDictionary<string,string>(StringComparer.Ordinal);
    public string ID{get{return Core.Fingerprint(Game,Rows);}}
    public Release(byte[] doc,byte[] sig){
        Core.Verify(doc,sig);
        Doc=doc;Sig=sig;
        var lines=Core.Utf.GetString(doc).Split('\n');
        Core.Check(lines.Length>=5&&lines[0]=="JET8/1"&&Regex.IsMatch(lines[1],@"^\d+\.\d+\.\d+(\.\d+)?$")&&Regex.IsMatch(lines[2],"^[A-F0-9]{64}$"),"Формат сборки неизвестен.");
        Version=Version.Parse(lines[1]);Game=lines[2];
        foreach(string line in lines.Skip(3).Where(x=>x.Length>0)){
            Core.Check(Regex.IsMatch(line,"^[A-F0-9]{64} "),"Повреждён список файлов.");
            var key=line.Substring(65);Core.Safe(key);
            Rows.Add(key,line.Substring(0,64));
        }
        Core.Check(Rows.ContainsKey("Jet8/Scripts/main.lua"),"В архиве нет Jet8.");
    }
    static byte[] Small(ZipArchiveEntry e,int max){
        Core.Check(e.Length<=max,"Слишком большой манифест.");
        using(var f=e.Open())using(var b=new BinaryReader(f)){
            byte[] a=b.ReadBytes(max+1);Core.Check(a.Length==e.Length,"Неверная длина манифеста.");return a;
        }
    }
    public static Release Extract(string file,string stage,string game,Action<string> say) {
        Core.Check(new FileInfo(file).Length<=Core.Max,"Превышен размер пакета.");
        using(var z=ZipFile.OpenRead(file)){
            var entries=z.Entries.ToDictionary(e=>e.FullName,StringComparer.OrdinalIgnoreCase);
            Core.Check(entries.Count<=4096&&entries.ContainsKey("manifest.txt")&&entries.ContainsKey("manifest.sig"),"Нужен подписанный Jet8-Windows.zip.");
            var r=new Release(Small(entries["manifest.txt"],1024*1024),Small(entries["manifest.sig"],1024));
            Core.Check(r.Game==game,"Этот пакет предназначен для другой версии DBH.");
            Core.Check(r.Rows.Count+2==entries.Count,"В пакете есть лишние файлы.");
            long total=0;int i=0;
            byte[] buf=new byte[131072];
            foreach(var kv in r.Rows){
                var e=entries[kv.Key];Core.Check(e.FullName==kv.Key,"Регистр имени не совпал.");
                if(i++%20==0)say("Проверка файлов   "+i+" / "+r.Rows.Count);
                string dest=Core.Join(stage,kv.Key);
                Directory.CreateDirectory(Path.GetDirectoryName(dest));
                using(var f=e.Open())using(var o=new FileStream(dest,FileMode.CreateNew,FileAccess.Write)){
                    int n;while((n=f.Read(buf,0,buf.Length))>0){
                        total+=n;Core.Check(total<=Core.Max,"Архив превышает лимит распаковки.");o.Write(buf,0,n);
                    }
                    Core.Check(o.Length==e.Length,"Повреждён файл.");
                }
                Core.Check(Core.Hash(dest)==kv.Value,"Не прошёл проверку "+kv.Key);
            }
            File.WriteAllBytes(Core.Join(stage,"Jet8/manifest.txt"),r.Doc);
            File.WriteAllBytes(Core.Join(stage,"Jet8/manifest.sig"),r.Sig);
            return r;
        }
    }
}
}
