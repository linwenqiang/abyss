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

    // Print only the HWND revalidated by Private30 on this exact iteration.
    // Save raw BGRA with a monotonic clock. No screen capture, interpolation or audio.
    public sealed class Movie : IDisposable {
        [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr source);
        [DllImport("gdi32.dll")] static extern IntPtr CreateDIBSection(IntPtr dc,int[] info,uint usage,out IntPtr data,IntPtr section,uint offset);
        [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc,IntPtr obj);
        [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr obj);
        [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
        [DllImport("gdi32.dll")] static extern bool GdiFlush();
        IntPtr pixels,dc,bitmap,old;
        FileStream raw;
        StreamWriter timestamps;
        const int size=Width*Height*4;
        readonly System.Diagnostics.Stopwatch clock=new();
        int count;

        public bool Recording => raw!=null && clock.Elapsed.TotalSeconds<11.4;
        public void Frame(IntPtr hwnd) {
            if(raw==null) {
                dc=CreateCompatibleDC(IntPtr.Zero);
                bitmap=CreateDIBSection(dc,new int[]{40,Width,-Height,32<<16|1,0,size,0,0,0,0},0,out pixels,IntPtr.Zero,0);
                if(dc==IntPtr.Zero || bitmap==IntPtr.Zero || pixels==IntPtr.Zero)throw new IOException("DIB creation failed");
                old=SelectObject(dc,bitmap);
                if(old==IntPtr.Zero)throw new IOException("DIB selection failed");
                raw=new FileStream(folder+"/living.bgra",FileMode.CreateNew,FileAccess.Write);
                timestamps=new StreamWriter(folder+"/living.csv");
                clock.Start();
            }
            if(!Recording)return;
            if(!PrintWindow(hwnd,dc,3))throw new IOException("private video capture failed");
            var ms=clock.Elapsed.TotalMilliseconds;
            if(!GdiFlush())throw new IOException("DIB flush failed");
            unsafe {raw.Write(new ReadOnlySpan<byte>((void*)pixels,size));}
            timestamps.WriteLine(FormattableString.Invariant($"{count++},{ms:F4}"));

        }
        public void Dispose(){
            if(old!=IntPtr.Zero)SelectObject(dc,old);
            if(bitmap!=IntPtr.Zero)DeleteObject(bitmap);
            if(dc!=IntPtr.Zero)DeleteDC(dc);
            raw?.Dispose();timestamps?.Dispose();
        }
    }

    static int Main(string[] args) {
        if(args.Length<2)return 2;
        folder=Path.GetFullPath(args[0]);
        var launch=args.Length==5 && (args[2]=="--launch-9305" || args[2]=="--check-9305")?new[]{args[3],args[4],args[2]}:null;
        var dir=Path.Combine(folder,launch==null?"AbyssV02_90":"AbyssV013_9305");
        if(!Path.GetFileName(folder).StartsWith("p0_")||File.Exists(folder+"/90.session")||File.Exists(folder+"/9305.session")||
            Directory.GetFileSystemEntries(dir+"/maps/EntryMap/script/.log").Length!=0)return 2;
        var map=Directory.GetFiles(dir+"/maps/EntryMap","*.gmp");
        if(map.Length!=1||Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(File.ReadAllBytes(map[0])))!=args[1])return 3;
        Environment.SetEnvironmentVariable("__COMPAT_LAYER","RunAsInvoker");
        try{var level=Path.GetFileNameWithoutExtension(map[0]);
            if(!System.Text.RegularExpressions.Regex.IsMatch(level,@"^[0-9]+$"))return 4;
            if((args.Length>3 && launch==null) || (args.Length==3 && args[2]!="--endurance" && args[2]!="--stress"))return 5;
            Private30.Run(dir,level,args.Length==3 && args[2]=="--endurance",args.Length==3 && args[2]=="--stress",launch);return 0;}
        catch(Exception e){Console.Error.WriteLine(e);return 1;}

    }
}
