using System;
using System.IO;
using System.Linq;
using System.Net;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Markup;
using System.Windows.Media;
using Microsoft.Win32;
using System.Windows.Media.Imaging;

namespace Jet8 {
internal sealed class App {
    readonly LauncherLog journal=new LauncherLog();
    Grid grid=(Grid)XamlReader.Parse(Core.Resource("Layout"));
    string settings=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Jet8Launcher","options.txt");
    bool busy;
    Install active;
    Button B(string n){return (Button)grid.FindName(n);}
    TextBox T(string n){return (TextBox)grid.FindName(n);}
    TextBlock L(string n){return (TextBlock)grid.FindName(n);}
    CheckBox Auto{get{return (CheckBox)grid.FindName("Auto");}}
    void Say(string s){journal.Progress(s);grid.Dispatcher.BeginInvoke(new Action(()=>L("Status").Text=s));}
    void Save(){
        Directory.CreateDirectory(Path.GetDirectoryName(settings));
        File.WriteAllLines(settings,new[]{T("Dir").Text.Trim(),"",Auto.IsChecked==true?"1":"0"},Core.Utf);
    }
    void Show(Install s){
        active=s;
        L("Version").Text=s==null?"Не настроено":s.Label;
        bool code=s!=null&&s.Valid;
        L("Code").Text=code?s.ID.Substring(0,16):"—";
        L("Code").ToolTip=code?s.ID:null;
        B("Play").IsEnabled=code;
        L("UpdateText").Text=s!=null&&!Directory.Exists(s.Mod)?"УСТАНОВИТЬ":"ОБНОВИТЬ"; B("Match").IsEnabled=code;
        B("Rollback").IsEnabled=s!=null&&s.HasBackup;
        B("Check").IsEnabled=B("Copy").IsEnabled=code;
        L("Hint").Text=Install.Busy()?"Игра запущена в Steam":code?"Выберите режим запуска":"Сначала установите моды";
        L("Compare").Text="Код включает версию игры и файлы мода.";
    }
    async void Run(string op,string file=null){
        if(busy)return;
        busy=true;grid.IsEnabled=false;
        var bar=(ProgressBar)grid.FindName("Progress");bar.Visibility=Visibility.Visible;
        try{
            string dir=T("Dir").Text.Trim().Trim('"');
            string selected=dir;
            string repo=Core.Resource("source");
            if(op=="start"||op=="refresh"){
                L("Status").Text="Ищем игру в библиотеках Steam…";
                dir=await Task.Run(()=>Install.Discover(dir));
            }
            T("Dir").Text=dir;
            if(String.IsNullOrWhiteSpace(dir)){
                Show(null);
                L("Status").Text="Игра не найдена. Выберите её папку в настройках.";
                return;
            }
            journal.Select(dir,op=="start"||op=="refresh",String.Equals(selected,dir,StringComparison.OrdinalIgnoreCase));
            journal.Action(op);
            bool auto=Auto.IsChecked==true;
            if(op=="rollback")Auto.IsChecked=false;
            Save();
            string message="Готово";
            bool success=true;
            L("Status").Text="Проверка игры и файлов сборки…";
            Install result=await Task.Run(()=>{
                Install i=new Install(dir);
                i.Stage=journal.Progress;i.Fault=journal.Error;
                journal.Build(i);
                if(op=="play"||op=="vanilla"){
                    Say("Ожидание запуска в Steam…");i.Launch(op=="play");
                    message=op=="play"?"UE4SS загружен. Следующий обычный запуск будет без модов.":"Запрос на запуск без Jet8 передан Steam.";
                }else if(op=="import"||op=="rollback"){
                    i.Apply(file,op=="rollback",null,Say);i=new Install(dir);
                    message=op=="rollback"?"Восстановлена предыдущая версия. Автообновление выключено.":"Подпись проверена. Сборка установлена.";
                }else if(i.Protected){
                    message="Локальная сборка защищена от замены.";
                }else if(op=="update"||(op=="start"&&i.AllowsStartup(auto,repo))){
                    try{
                        bool ok=i.Update(repo,Say,op=="start");
                        message=ok?"Новая версия установлена.":i.CachedOnly?"Архив текущей версии сохранён.":"У вас последняя версия.";
                        if(ok)i=new Install(dir);
                    }catch(Exception e){success=false;message="Обновление недоступно. "+e.Message;}
                }
                else if(op=="start"&&!auto)message="Автообновление выключено.";
                else if(op=="start"&&Install.Busy(i.Game))message="Игра запущена. Автообновление пропущено.";
                else if(!i.Valid)message="Нажмите «Установить» или выберите подписанный архив.";
                else message="Готово к запуску.";
                if(success){
                    journal.Progress(message);
                    if(op=="rollback"||op=="import"||message=="Новая версия установлена.")journal.Build(i);
                    journal.Action("done");
                }else journal.Progress("Загрузка прервана.");
                return i;
            });
            Show(result);L("Status").Text=message;
        }catch(Exception e){journal.Error(e);L("Status").Text=e.Message;}
        finally{busy=false;bar.Visibility=Visibility.Collapsed;grid.IsEnabled=true;}
    }
    internal static void Art(Grid root){
        try{
            var steam=Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam","SteamPath",null) as string;
            if(String.IsNullOrWhiteSpace(steam))return;
            var dir=Core.Join(steam,"appcache/librarycache/2625420");
            if(!Directory.Exists(dir))return;
            foreach(string name in new[]{"logo.png","library_capsule.jpg","library_hero_blur.jpg"}){
                string f=Directory.GetFiles(dir,name,SearchOption.AllDirectories).OrderByDescending(File.GetLastWriteTimeUtc).FirstOrDefault();
                if(f==null)continue;
                var pic=new BitmapImage();
                pic.BeginInit();pic.CacheOption=BitmapCacheOption.OnLoad;
                pic.UriSource=new Uri(f,UriKind.Absolute);pic.EndInit();pic.Freeze();
                if(name=="logo.png"){
                    ((Image)root.FindName("Logo")).Source=pic;
                    ((TextBlock)root.FindName("LogoText")).Visibility=Visibility.Collapsed;
                }else if(name=="library_capsule.jpg"){
                    var cover=new ImageBrush(pic){Viewbox=new Rect(0,.25,1,.688),ViewboxUnits=BrushMappingMode.RelativeToBoundingBox,Stretch=Stretch.UniformToFill};
                    ((Border)root.FindName("Cover")).Background=cover;
                    ((TextBlock)root.FindName("ArtText")).Visibility=Visibility.Collapsed;
                }else ((Image)root.FindName("Backdrop")).Source=pic;
            }
        }catch(Exception){ /* Missing local artwork must not block launch. */ }
    }
    void Panel(string name){
        ((Grid)grid.FindName("Modal")).Visibility=name==""?Visibility.Collapsed:Visibility.Visible;
        ((StackPanel)grid.FindName("Options")).Visibility=name=="Options"?Visibility.Visible:Visibility.Collapsed;
        ((StackPanel)grid.FindName("Pair")).Visibility=name=="Pair"?Visibility.Visible:Visibility.Collapsed;
        L("Title").Text=name=="Options"?"НАСТРОЙКИ":"СВЕРИТЬ ВЕРСИИ";
    }
    public void Start(){
        Art(grid);
        var w=new Window{Title="Jet8   /   Drive Beyond Horizons",WindowStartupLocation=WindowStartupLocation.CenterScreen,Background=Brushes.Black,
            Content=new Viewbox{Child=grid},Width=Math.Min(1096,SystemParameters.WorkArea.Width),Height=Math.Min(690,SystemParameters.WorkArea.Height),MinWidth=710,MinHeight=500};
        string[] cfg=new string[0];
        try{if(File.Exists(settings))cfg=File.ReadAllLines(settings);}
        catch(IOException){journal.SettingsFailure();}catch(UnauthorizedAccessException){journal.SettingsFailure();}
        T("Dir").Text=cfg.Length>0?cfg[0]:"";
        
        Auto.IsChecked=cfg.Length>2?cfg[2]=="1":true;
        Show(null);
        T("Dir").TextChanged+=(s,e)=>{if(!busy)Show(null);};
        T("Dir").KeyDown+=(s,e)=>{if(e.Key==System.Windows.Input.Key.Enter)Run("refresh");};
        B("Browse").Click+=(s,e)=>{
            using(var d=new System.Windows.Forms.FolderBrowserDialog{Description="Выберите папку Drive Beyond Horizons",ShowNewFolderButton=false}){
                if(d.ShowDialog()==System.Windows.Forms.DialogResult.OK){T("Dir").Text=d.SelectedPath;Panel("");Run("start");}
            }
        };
        B("Exit").Click+=(s,e)=>w.Close();
        B("Settings").Click+=(s,e)=>Panel("Options");
        B("Match").Click+=(s,e)=>Panel("Pair");
        B("Back").Click+=(s,e)=>{Panel("");if(active==null)Run("refresh");else try{Save();journal.Action("settings");}catch(Exception ex){journal.Error(ex);L("Status").Text=ex.Message;}};
        w.PreviewKeyDown+=(s,e)=>{if(!busy&&e.Key==System.Windows.Input.Key.Escape)Panel("");};
        B("Play").Click+=(s,e)=>Run("play");
        B("Vanilla").Click+=(s,e)=>Run("vanilla");
        B("Import").Click+=(s,e)=>{
            var d=new OpenFileDialog{Filter="Подписанная сборка Jet8|*.zip"};
            if(d.ShowDialog()==true)Run("import",d.FileName);
        };
        B("Rollback").Click+=(s,e)=>Run("rollback");
        B("Update").Click+=(s,e)=>Run("update");
        B("Copy").Click+=(s,e)=>{try{Clipboard.SetText(active.ID);L("Status").Text="Полный код сборки скопирован.";}catch(Exception ex){journal.Error(ex);L("Status").Text=ex.Message;}};
        B("Check").Click+=(s,e)=>{
            journal.Action("compare");
            var x=T("Their").Text.Trim().Replace("-","").Replace(" ","").ToUpperInvariant();
            L("Compare").Text=x.Length!=64&&x.Length!=16?"Введите 16 или 64 символа.":active.ID.StartsWith(x,StringComparison.Ordinal)?(x.Length==64?"Сборки совпадают.":"Короткие коды совпадают."):"Коды различаются. Проверьте версии.";
        };
        w.Closing+=(s,e)=>{if(busy){e.Cancel=true;return;}try{Save();}catch(Exception ex){journal.Error(ex);}journal.Action("close");};
        w.Loaded+=(s,e)=>Run("start");
        new Application().Run(w);
    }
    [STAThread] static int Main(string[] args){
        bool owner;
        using(var mutex=new Mutex(true,@"Local\Jet8Launcher-DBH",out owner)){
            if(!owner)return 1;
            ServicePointManager.SecurityProtocol=SecurityProtocolType.Tls12;
            try{
                if(args.Length==1&&args[0]=="--self-test")return Test.Run();
                new App().Start();return 0;
            }catch(Exception e){
                if(args.Length>0)return 2;
                MessageBox.Show(e.Message,"Jet8");return 1;
            }
        }
    }
}
}


