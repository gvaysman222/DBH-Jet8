using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Globalization;
using System.Net;
using System.Text.RegularExpressions;
using System.Threading;
using System.Security.Cryptography;
using Microsoft.Win32;
namespace Jet8 {
internal sealed class Install {
    public string Game,Bin,Mod,Home,Proxy,Off,GameHash,ID="",Label="Не установлена";
    public Version Current=new Version(0,0,0);
    public bool Valid;
    public bool Signed {get;private set;}
    public bool Protected {get{return Directory.Exists(Mod)&&!(Signed&&Valid);}}
    public bool AllowsStartup(bool enabled,string repo) {
        return enabled && !String.IsNullOrWhiteSpace(repo) && !Protected && !Busy(Game);
    }
    public static string Discover(){
        string steam=Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam","SteamPath","") as string;
        if(!String.IsNullOrWhiteSpace(steam)){
            var vdf=Core.Join(steam,"steamapps/libraryfolders.vdf");
            if(File.Exists(vdf))foreach(Match m in Regex.Matches(File.ReadAllText(vdf),"\"path\"\\s+\"([^\"]+)\"")){
                string p=Core.Join(m.Groups[1].Value.Replace(@"\\",@"\"),"steamapps/common/Drive Beyond Horizons");
                if(File.Exists(Core.Join(Core.Bin(p),Core.Shipping)))return p;
            }
        }
        return @"E:\SteamLibrary\steamapps\common\Drive Beyond Horizons";
    }
    public Install(string dir){
        Game=Path.GetFullPath(dir).TrimEnd('\\');Bin=Core.Bin(Game);
        Core.Check(File.Exists(Core.Join(Bin,Core.Shipping)),"Выберите папку Drive Beyond Horizons в библиотеке Steam.");
        Mod=Core.Join(Bin,"ue4ss/Mods/Jet8");Home=Core.Join(Bin,"Jet8-backup");
        Proxy=Core.Join(Bin,"dwmapi.dll");Off=Proxy+".Jet8-off";
        foreach(string p in new[]{Bin,Home,Core.Join(Bin,"ue4ss"),Core.Join(Bin,"ue4ss/Mods"),Mod})if(Directory.Exists(p))Core.Ordinary(p);
        GameHash=Core.GameHash(Game);
        if(!Directory.Exists(Mod))return;
        var manifest=Core.Join(Mod,"manifest.txt");
        Label="Проверка не пройдена";
        try{
            var inventory=Core.Inventory(Mod);
            ID=Core.Fingerprint(GameHash,inventory);
            if(File.Exists(manifest)||File.Exists(Core.Join(Mod,"manifest.sig"))){
                var r=Read(Mod);
                Current=r.Version;Valid=GameHash==r.Game && r.ID==ID;Signed=true;
                Label="v"+r.Version+(Valid?"":" • изменена");
            }else{Label="Локальная";Valid=true;}
        }catch(InvalidDataException){}
        catch(CryptographicException){}
        catch(IOException){}
    }
    static Release Read(string dir){
        return new Release(File.ReadAllBytes(Core.Join(dir,"manifest.txt")),File.ReadAllBytes(Core.Join(dir,"manifest.sig")));
    }
    public static bool Busy(string game=null){
        foreach(string name in new[]{"DriveBeyondHorizons-Win64-Shipping","DriveBeyondHorizons"}){
            foreach(var p in Process.GetProcessesByName(name)){
                using(p){
                    if(game==null)return true;
                    try{
                        string file=p.MainModule.FileName;
                        if(file.StartsWith(game.TrimEnd('\\')+"\\",StringComparison.OrdinalIgnoreCase))return true;
                    }catch(InvalidOperationException){if(!p.HasExited)return true;}
                    catch(System.ComponentModel.Win32Exception){return true;}
                }
            }
        }
        return false;
    }
    void Closed(){Core.Check(!Busy(Game),"Закройте DBH перед этой операцией.");}
    void RestoreProxy(){
        if(File.Exists(Proxy)){
            Core.Ordinary(Proxy);
            Core.Check(!File.Exists(Off)&&Core.Hash(Proxy)==Core.Proxy,"В Win64 есть другой dwmapi.dll. Конфликтующий файл не изменён.");
            File.Move(Proxy,Off);
        }
    }
    public void Loader(){
        Core.Check(File.Exists(Off)&&Core.Hash(Off)==Core.Proxy,"Нет совместимого загрузчика. Нужен стартовый комплект Jet8.");
        string dll=Core.Join(Bin,"ue4ss/UE4SS.dll"),conf=Core.Join(Bin,"ue4ss/Mods/mods.txt");
        Core.Check(File.Exists(dll)&&Core.Hash(dll)==Core.UE,"Проверьте версию UE4SS.");
        Core.Check(File.Exists(conf)&&Regex.IsMatch(File.ReadAllText(conf),@"(?m)^\s*Jet8\s*:\s*1\s*$"),"Jet8 отключён в mods.txt.");
    }
    public void Launch(bool mods){
        Core.Check(!Busy(),"DBH уже запущена.");
        Closed();RestoreProxy();
        if(mods){
            Loader();
            Core.Check(Valid,"Для игры с модами установите проверенную сборку Jet8.");
        }
        try {
            if(mods)File.Move(Off,Proxy);
            Process.Start(new ProcessStartInfo("steam://rungameid/2625420"){UseShellExecute=true});
            if(!mods)return;
            var clock=Stopwatch.StartNew();
            while(clock.Elapsed.TotalSeconds<120){
                Thread.Sleep(300);
                foreach(var p in Process.GetProcessesByName("DriveBeyondHorizons-Win64-Shipping")){
                    try {
                        if(!String.Equals(p.MainModule.FileName,Core.Join(Bin,Core.Shipping),StringComparison.OrdinalIgnoreCase))continue;
                        foreach(ProcessModule dll in p.Modules)
                            if(String.Equals(dll.FileName,Core.Join(Bin,"ue4ss/UE4SS.dll"),StringComparison.OrdinalIgnoreCase))return;
                    } catch(System.ComponentModel.Win32Exception){} catch(InvalidOperationException){}
                    finally{p.Dispose();}
                }
            }
            throw new IOException("Загрузка UE4SS за 120 секунд не подтвердилась.");
        }finally{if(mods) RestoreProxy();}
    }
    string[] History(){
        if(!Directory.Exists(Home))return new string[0];
        return Directory.GetDirectories(Home,"save-*").Where(p=>File.Exists(Core.Join(p,"Scripts/main.lua"))).OrderByDescending(x=>x).ToArray();
    }
    public bool HasBackup {get{return History().Length>0;}}
    // Antivirus and sync clients may retain a short-lived directory handle.
    static void MoveFolder(string source,string destination){
        for(int attempt=0;;attempt++){
            try{Directory.Move(source,destination);return;}
            catch(IOException){if(attempt>=12||!Directory.Exists(source)||Directory.Exists(destination))throw;}
            catch(UnauthorizedAccessException){if(attempt>=12)throw;}
            Thread.Sleep(Math.Min(800,80*(attempt+1)));
        }
    }
    public void Apply(string file,bool rollback,Version online,Action<string> say,bool automatic=false){
        if(automatic)Core.Check(!Protected,"Локальная сборка защищена.");
        Closed();RestoreProxy();
        Directory.CreateDirectory(Home);
        var stage=Core.Join(Home,"pending-"+Guid.NewGuid().ToString("N"));
        var dest=Core.Join(stage,"Jet8");
        var old=Core.Join(Home,"save-"+DateTime.UtcNow.ToString("yyyyMMdd-HHmmss-fffffff")+"-"+Guid.NewGuid().ToString("N"));
        bool placedLoader=false,moved=false;
        try{
            if(rollback){
                var src=History().FirstOrDefault();
                Core.Check(src!=null,"Нет резервной копии.");
                Core.CopyTree(src,dest);
                var inv=Core.Inventory(dest);
                if(File.Exists(Core.Join(dest,"manifest.txt"))){
                    var r=Read(dest);
                    Core.Check(r.Game==GameHash&&r.ID==Core.Fingerprint(GameHash,inv),"Резервная копия не совпадает с подписью или версией игры.");
                }
            } else {
                var r=Release.Extract(file,stage,GameHash,say);
                if(online!=null)Core.Check(r.Version==online&&r.Version>Current,"Версия архива не соответствует релизу.");
                if(!File.Exists(Off)&&!Directory.Exists(Core.Join(Bin,"ue4ss"))){
                    var loader=Core.Join(stage,"Loader");
                    foreach(string n in Core.LoaderFiles)Core.Check(File.Exists(Core.Join(loader,n)),"Нужен стартовый комплект с UE4SS.");
                    Core.Check(Core.Hash(Core.Join(loader,Core.LoaderFiles[0]))==Core.Proxy&&Core.Hash(Core.Join(loader,Core.LoaderFiles[1]))==Core.UE,"Неизвестный загрузчик.");
                    MoveFolder(Core.Join(loader,"ue4ss"),Core.Join(Bin,"ue4ss"));
                    placedLoader=true;
                    File.Move(Core.Join(loader,Core.LoaderFiles[0]),Off);
                }
            }
            Loader();
            say("Сохранение локального состояния…");
            string state=Core.Join(dest,"state");
            if(Directory.Exists(state))Directory.Delete(state,true);
            Core.CopyTree(Core.Join(Mod,"state"),state);
            Closed();
            if(automatic) {
                var check=new Install(Game);
                Core.Check(!check.Protected && check.ID==ID && check.GameHash==GameHash,
                    "Во время загрузки сборка изменилась. Установка отменена.");
            }
            if(Directory.Exists(Mod)){MoveFolder(Mod,old);moved=true;}
            MoveFolder(dest,Mod);
        }catch{
            if(moved&&!Directory.Exists(Mod))MoveFolder(old,Mod);
            if(placedLoader&&!Directory.Exists(Mod)){
                if(File.Exists(Off))File.Move(Off,Core.Join(stage,Core.LoaderFiles[0]));
                MoveFolder(Core.Join(Bin,"ue4ss"),Core.Join(stage,"ue4ss"));
            }
            throw;
        }finally{if(Directory.Exists(stage))try{Directory.Delete(stage,true);}catch(IOException){}}
    }
    // The marker and all parts must originate at this exact HTTPS endpoint.
    const string Source="https://raw.githubusercontent.com/gvaysman222/DBH-Jet8/main/updates/";
    const int MaxParts=32, MaxPartBytes=32*1024*1024, MaxMarkerBytes=256;
    static void Fetch(string relative,Action<Stream,long> consume){
        for(int attempt=0;;attempt++){
            try{
                FetchOnce(relative,consume);
                return;
            }catch(WebException ex){
                var response=ex.Response as HttpWebResponse;
                int code=response==null?0:(int)response.StatusCode;
                if(response!=null) response.Dispose();
                if(attempt>=3||(code!=0&&code!=408&&code!=429&&code<500))throw;
            }catch(IOException){
                if(attempt>=3)throw;
            }
            Thread.Sleep(1200<<attempt);
        }
    }
    static void FetchOnce(string relative,Action<Stream,long> consume){
        var req=(HttpWebRequest)WebRequest.Create(Source+relative);
        req.UserAgent="Jet8-Launcher/1";
        req.AllowAutoRedirect=false;
        req.Proxy=null;
        req.Timeout=20000;req.ReadWriteTimeout=30000;
        req.CachePolicy=new System.Net.Cache.RequestCachePolicy(System.Net.Cache.RequestCacheLevel.NoCacheNoStore);
        using(var resp=(HttpWebResponse)req.GetResponse()){
            if(resp.StatusCode!=HttpStatusCode.OK)throw new InvalidDataException();
            using(var stream=resp.GetResponseStream())consume(stream,resp.ContentLength);
        }
    }
    static void CopyLimited(Stream source,long declared,Stream dest,int limit,byte[] buffer,Action<int> progress){
        if(declared==0||declared>limit||declared< -1)throw new InvalidDataException();
        int total=0,n;
        while((n=source.Read(buffer,0,Math.Min(buffer.Length,limit-total+1)))>0){
            total+=n;
            if(total>limit||dest.Length+n>Core.Max)throw new InvalidDataException();
            dest.Write(buffer,0,n);
            if(progress!=null)progress(total);
        }
        if(total==0||(declared>=0&&total!=declared))throw new EndOfStreamException();
    }
    static string Marker(Stream stream,long declared){
        using(var dest=new MemoryStream()){
            CopyLimited(stream,declared,dest,MaxMarkerBytes,new byte[MaxMarkerBytes+1],null);
            return Core.Utf.GetString(dest.ToArray());
        }
    }
    // Use a synchronous stream consumer so no response, URL or file path
    // ever escapes into the UI. The local test harness supplies memory streams.
    bool UpdateCore(Action<string> say,bool automatic,Action<string,Action<Stream,long>> fetch){
        string message="Не удалось проверить обновления. Попробуйте ещё раз.";
        string tmp=null;
        try{
            if(automatic&&Protected)return false;
            if(Busy(Game)){
                message="Закройте DBH перед обновлением.";
                throw new InvalidOperationException();
            }
            say("Проверяем обновления…");
            string line=null;
            fetch("stable.txt",(stream,len)=>line=Marker(stream,len));
            message="Сведения об обновлении повреждены. Повторите проверку позже.";
            var match=Regex.Match(line,@"\A([0-9]{1,10}(?:\.[0-9]{1,10}){2,3}) ([1-9]|[12][0-9]|3[0-2]) ([0-9A-Fa-f]{64})(?:\r?\n)?\z",RegexOptions.CultureInvariant);
            Version version;
            if(!match.Success||!Version.TryParse(match.Groups[1].Value,out version)||version.ToString()!=match.Groups[1].Value)
                throw new InvalidDataException();
            if(version<=Current)return false;
            int count=Int32.Parse(match.Groups[2].Value,CultureInfo.InvariantCulture);
            string hash=match.Groups[3].Value;
            message="Не удалось загрузить обновление. Проверьте соединение и место на диске.";
            string name=Path.Combine(Path.GetTempPath(),"Jet8-"+Guid.NewGuid().ToString("N")+".zip");
            using(var dest=new FileStream(name,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
                tmp=name;
                var buf=new byte[131072];
                for(int part=1;part<=count;part++){
                    var suffix=part.ToString("D3",CultureInfo.InvariantCulture);
                    string label="Загрузка v"+version+"   ·   "+part+" из "+count;
                    say(label);
                    long start=dest.Length,last=start;
                    fetch("v"+version+"/"+Core.Package+"."+suffix,(stream,len)=>{
                        // Retrying a truncated response must never append to the failed part.
                        if(dest.Length!=start){
                            dest.SetLength(start);dest.Position=start;last=start;
                            say(label+"   ·   повторная загрузка");
                        }
                        CopyLimited(stream,len,dest,MaxPartBytes,buf,bytes=>{
                            if(dest.Length-last>=1048576){
                                last=dest.Length;
                                say(label+"   ·   "+(last/1048576)+" МБ");
                            }
                        });
                    });
                }
            }
            message="Проверка целостности не пройдена. Загрузите обновление заново.";
            say("Проверяем целостность архива…");
            using(var locked=new FileStream(tmp,FileMode.Open,FileAccess.Read,FileShare.Read)){
                using(var sha=SHA256.Create()){
                    if(!String.Equals(Core.Hex(sha.ComputeHash(locked)),hash,StringComparison.OrdinalIgnoreCase))
                        throw new InvalidDataException();
                }
                message="Не удалось установить обновление. Проверьте версию игры и закройте DBH.";
                say("Проверяем подпись и совместимость…");
                // Apply calls Release.Extract, which requires the embedded RSA
                // key, signed version, game hash and every manifest entry.
                Apply(tmp,false,version,say,automatic);
            }
            return true;
        }catch(WebException e){
            if(e.Response!=null)try{e.Response.Dispose();}catch(Exception){}
            throw new IOException("Сервер обновлений недоступен. Повторите попытку позже.");
        }catch(InvalidDataException e){
            // Map known local failures, never forward a filename from the archive.
            if(e.Message=="Подпись пакета недействительна."||e.Message=="Этот пакет предназначен для другой версии DBH.")
                throw new IOException(e.Message);
            throw new IOException(message);
        }catch(CryptographicException){
            throw new IOException("Не удалось подтвердить подпись обновления.");
        }catch(Exception){
            throw new IOException(message);
        }finally{
            if(tmp!=null)try{File.Delete(tmp);}catch(Exception){}
        }
    }
    // The legacy argument never selects a URL.
    public bool Update(string repo,Action<string> say,bool automatic=false){
        return UpdateCore(say,automatic,Fetch);
    }
}
}

