using System;
using System.IO;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Controls;
using System.Windows.Markup;
namespace Jet8 {
internal static class Test {
    public static int Run(){
        string dir=Path.Combine(Path.GetDirectoryName(typeof(Test).Assembly.Location),"test");
        Directory.CreateDirectory(dir);
        try{
            Grid grid=(Grid)XamlReader.Parse(Core.Resource("Layout"));
            foreach(var s in "Play Vanilla Copy Their Compare Rollback Browse Dir Settings Back Match Modal Cover Update Import Auto Hint Code Progress Status".Split(' '))
                Core.Check(grid.FindName(s)!=null,s);
            App.Art(grid);
            ((TextBox)grid.FindName("Dir")).Text=@"E:\SteamLibrary\steamapps\common\Drive Beyond Horizons";
            ((TextBlock)grid.FindName("Code")).Text="0123456789ABCDEF";
            ((TextBlock)grid.FindName("Version")).Text="v1.0.0";
            grid.Measure(new Size(1080,650));grid.Arrange(new Rect(0,0,1080,650));grid.UpdateLayout();
            var bmp=new RenderTargetBitmap(1080,650,96,96,PixelFormats.Pbgra32);
            bmp.Render(grid);
            var enc=new PngBitmapEncoder();
            enc.Frames.Add(BitmapFrame.Create(bmp));
            using(var file=File.Create(Path.Combine(dir,"preview.png")))enc.Save(file);
            foreach(string key in new[]{"Jet8/Scripts/../test","Jet8/../../path","Loader/wrong.exe","Jet8/Scripts/CON","Jet8/state/file","Jet8/Scripts/a:b"}){
                bool failed=false;try{Core.Safe(key);}catch(InvalidDataException){failed=true;}
                Core.Check(failed,key);
            }
            File.WriteAllText(Path.Combine(dir,"result.txt"),"OK: WPF and archive path protection");
            return 0;
        }catch(Exception e){File.WriteAllText(Path.Combine(dir,"result.txt"),e.ToString());return 2;}
    }
}
}



