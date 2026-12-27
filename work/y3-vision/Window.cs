using System;
using System.IO;
using System.Runtime.InteropServices;
internal static class Window {
    public const int Width=2560, Height=1440;
    static string folder;
    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr hwnd, IntPtr hdc, uint flags);
    static long next;
    static int samples,last;
    public static void Poll(IntPtr hwnd,int shot,int width,int height){
        if(Environment.TickCount64 < next && shot==last)return; last=shot;
        next=Environment.TickCount64+350;
        using var bmp=new System.Drawing.Bitmap(width,height,System.Drawing.Imaging.PixelFormat.Format24bppRgb);
        using(var g=System.Drawing.Graphics.FromImage(bmp)){
            var dc=g.GetHdc();
            try{if(!PrintWindow(hwnd,dc,3))throw new IOException("PrintWindow failed");}finally{g.ReleaseHdc(dc);}
        }
        var tick=Environment.TickCount64;
        bmp.Save(Path.Combine(folder,$"p{++samples:D3}.png"),System.Drawing.Imaging.ImageFormat.Png);
        File.AppendAllText(folder+"/window.csv",$"{samples},{shot},{tick},{width},{height}\n");
    }

    static int Main(string[] args) {
        folder=Path.GetFullPath(args[0]);
        var dir=Path.Combine(folder,"AbyssV02_90");
        if(!Path.GetFileName(folder).StartsWith("p0_")||File.Exists(folder+"/90.session")||
            Directory.GetFileSystemEntries(dir+"/maps/EntryMap/script/.log").Length!=0)return 2;
        var map=Directory.GetFiles(dir+"/maps/EntryMap","*.gmp");
        if(map.Length!=1||Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(File.ReadAllBytes(map[0])))!=args[1])return 3;
        Environment.SetEnvironmentVariable("__COMPAT_LAYER","RunAsInvoker");
        try{var level=Path.GetFileNameWithoutExtension(map[0]);
            if(!System.Text.RegularExpressions.Regex.IsMatch(level,@"^[0-9]+$"))return 4;
            Private30.Run(dir,level,args.Length==3 && args[2]=="--endurance");return 0;}
        catch(Exception e){Console.Error.WriteLine(e);return 1;}

    }
}
