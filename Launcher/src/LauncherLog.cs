using System;
using System.IO;
using System.Reflection;
using System.Collections.Generic;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Win32.SafeHandles;

[assembly: AssemblyVersion("0.5.3.0")]
[assembly: AssemblyFileVersion("0.5.3.0")]
[assembly: AssemblyInformationalVersion("0.5.3")]

namespace Jet8 {
// One instance per launcher process. Never accept raw exception messages,
// command lines, paths, clipboard values or download URLs as log records.
internal sealed class LauncherLog {
    const string Header="# Jet8 Launcher session log / 1 ";
    static readonly UTF8Encoding Utf=new UTF8Encoding(false,true);
    static readonly string VersionText=typeof(LauncherLog).Assembly.GetName().Version.ToString(3);
    readonly object sync=new object();
    readonly Dictionary<string,byte[]> opened=new Dictionary<string,byte[]>(StringComparer.OrdinalIgnoreCase);
    string current;
    bool settingsFailed;

    [StructLayout(LayoutKind.Sequential)]
    struct Info {
        public uint Attributes;
        public System.Runtime.InteropServices.ComTypes.FILETIME Created,Accessed,Modified;
        public uint Serial,SizeHigh,SizeLow,Links,IndexHigh,IndexLow;
    }
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern bool GetFileInformationByHandle(SafeFileHandle hFile,out Info data);
    static bool Plain(string path){
        return (File.GetAttributes(path)&FileAttributes.ReparsePoint)==0;
    }
    static bool NormalTree(string dir){
        for(var p=new DirectoryInfo(dir);p!=null;p=p.Parent)
            if(!Plain(p.FullName))return false;
        return true;
    }
    static string Stamp(){
        return DateTimeOffset.Now.ToString("yyyy-MM-dd HH:mm:ss.fff zzz",CultureInfo.InvariantCulture);
    }
    static bool IsOurs(FileStream f,byte[] own){
        int bytes=Utf.GetByteCount(Header)+32+1;
        if(f.Length<bytes)return false;
        byte[] line=new byte[bytes];
        if(f.Read(line,0,bytes)!=bytes)return false;
        if(own!=null){
            for(int i=0;i<bytes;i++)if(line[i]!=own[i])return false;
            return true;
        }
        return Regex.IsMatch(Utf.GetString(line),@"\A"+Regex.Escape(Header)+@"[a-f0-9]{32}\n\z");
    }
    void Append(string text){
        if(current==null)return;
        string path=current;
        string dir=Path.GetDirectoryName(path);
        if(!NormalTree(dir))return;
        byte[] marker;
        bool first=!opened.TryGetValue(path,out marker);
        bool exists=File.Exists(path);
        if(!exists&&!first)return;
        if(exists&&!Plain(path))return;
        using(var stream=new FileStream(path,exists?FileMode.Open:FileMode.CreateNew,
                                        FileAccess.ReadWrite,FileShare.Read)){
            Info info;
            if(!GetFileInformationByHandle(stream.SafeFileHandle,out info)||info.Links!=1||
               (info.Attributes&(uint)FileAttributes.ReparsePoint)!=0||!NormalTree(dir)||!Plain(path))return;
            if(exists&&!IsOurs(stream,marker))return;
            if(first){
                marker=Utf.GetBytes(Header+Guid.NewGuid().ToString("N")+"\n");
                opened.Add(path,marker);
                stream.SetLength(0);stream.Position=0;
                stream.Write(marker,0,marker.Length);
                text="Лаунчер Jet8 "+VersionText+" открыт.\n"+Stamp()+"  "+text;
            }else stream.Seek(0,SeekOrigin.End);
            byte[] record=Utf.GetBytes(Stamp()+"  "+text+"\n");
            stream.Write(record,0,record.Length);
        }
    }
    // Failures are local to diagnostics; the launcher must still run.
    void Record(string text){
        lock(sync)try{Append(text);}catch(Exception){}
    }
    public void Select(string game,bool searched,bool restored){
        lock(sync){
            current=null;
            try{
                if(String.IsNullOrWhiteSpace(game))return;
                string folder=Path.GetFullPath(game);
                string exe=Core.Join(Core.Bin(folder),Core.Shipping);
                if(!File.Exists(exe)||!Plain(exe)||!NormalTree(Path.GetDirectoryName(exe)))return;
                string dir=Core.Join(folder,"Jet8");
                Directory.CreateDirectory(dir);
                if(!NormalTree(dir))return;
                current=Core.Join(dir,"launcher.log");
                Append(!searched?"Папка игры проверена.":restored?"Сохранённая папка игры найдена.":"Игра найдена в библиотеке Steam.");
                if(settingsFailed){Append("Не удалось прочитать настройки запуска.");settingsFailed=false;}
            }catch(Exception){current=null;}
        }
    }
    public void SettingsFailure(){settingsFailed=true;}
    public void Action(string op){
        switch(op){
        case "start":Record("Проверка при открытии.");break;
        case "refresh":Record("Обновление сведений об игре.");break;
        case "play":Record("Запуск с модами.");break;
        case "vanilla":Record("Обычный запуск.");break;
        case "update":Record("Запрошено обновление.");break;
        case "rollback":Record("Запрошен откат.");break;
        case "import":Record("Выбран локальный подписанный архив.");break;
        case "settings":Record("Настройки сохранены.");break;
        case "compare":Record("Выполнена сверка версий.");break;
        case "close":Record("Лаунчер закрыт.");break;
        case "done":Record("Операция завершена.");break;
        }
    }
    public void Build(Install i){
        if(i==null)return;
        Record(i.Signed?"Версия мода "+i.Current+(i.Valid?". Подпись и файлы проверены.":". Содержимое или версия игры изменены."):
               i.Valid?"Локальная сборка мода.":i.Protected?"Проверка мода не пройдена.":"Мод ещё не установлен.");
    }
    // Whitelist progress from the installer; no logging of arbitrary UI text.
    public void Progress(string s){
        if(s==null||s.Length>140)return;
        switch(s){
        case "Проверяем обновления…":case "Проверяем целостность архива…":
        case "Проверяем подпись и совместимость…":case "Сохранение локального состояния…":
        case "Ожидание запуска в Steam…":case "UE4SS проверен.":case "UE4SS загружен.":
        case "Запрос запуска отправлен Steam.":case "Обычный запуск восстановлен.":
        case "Файлы установлены.":case "Откат завершён.":case "Восстановление резервной копии…":
        case "Резервная копия создана.":case "Подпись и файлы архива проверены.":
        case "Установка обновления…":case "Архив сохранён.":case "Архив уже в кэше.":
        case "Локальная сборка защищена от замены.":case "У вас последняя версия.":
        case "Архив текущей версии сохранён.":case "Новая версия установлена.":
        case "Игра запущена. Автообновление пропущено.":case "Автообновление выключено.":
        case "Загрузка прервана.":case "Запуск UE4SS не подтверждён.":
            Record(s);return;
        }
        if(Regex.IsMatch(s,@"\A(?:Проверка файлов   [0-9]+ / [0-9]+|Версия обновления [0-9.]+|Загрузка v[0-9.]+   ·   [0-9]+ из [0-9]+(?:   ·   (?:[0-9]+ МБ|повторная загрузка))?)\z"))
            Record(s);
    }
    public void Error(Exception e){
        if(e==null)return;
        string category=e is UnauthorizedAccessException?"Недостаточно прав":e is InvalidDataException?"Проверка данных":
            e is System.Net.WebException?"Сеть":e is System.Security.Cryptography.CryptographicException?"Подпись":
            e is IOException?"Чтение или запись":e is InvalidOperationException?"Состояние приложения":"Операция";
        Record("Ошибка. "+category+". Код 0x"+e.HResult.ToString("X8",CultureInfo.InvariantCulture)+".");
    }
}
}
