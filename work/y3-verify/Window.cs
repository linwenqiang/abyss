// Only the copy's own scene can request a fixed set of private-window gestures.
// Private30 checks ownership, Job, active desktop and client rect before each Poll.
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

internal static partial class Window {
    public const int Width=2560, Height=1440;
    static string folder, logfile, desk, active;
    static int owner, sent, lastShot;
    static readonly Stopwatch clock=Stopwatch.StartNew();

    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr hwnd, IntPtr dc, uint flags);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out int owner);
    [DllImport("user32.dll")] static extern IntPtr GetThreadDesktop(uint id);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] static extern IntPtr OpenInputDesktop(uint flags,bool inherit,uint rights);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr OpenDesktopW(string name,uint flags,bool inherit,uint rights);
    delegate bool ListWindow(IntPtr hwnd, IntPtr arg);
    [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr h,ListWindow callback,IntPtr arg);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
    [DllImport("user32.dll",SetLastError=true)] static extern bool SetThreadDesktop(IntPtr h);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern bool GetUserObjectInformationW(
        IntPtr h,int kind,StringBuilder name,int count,out int length);
    [DllImport("user32.dll",SetLastError=true)] static extern bool PostMessageW(IntPtr h,uint msg,IntPtr wp,IntPtr lp);
    [DllImport("user32.dll")] static extern uint MapVirtualKeyW(uint code,uint kind);
    static void Need(bool ok, string why) { if(!ok) throw new InvalidOperationException(why); }
    static string Name(IntPtr h) {
        var text=new StringBuilder(512);
        Need(h!=IntPtr.Zero && GetUserObjectInformationW(h,2,text,1024,out _),"desktop lookup");
        return text.ToString();
    }
    static string Read(string f) {
        using var stream=new FileStream(f,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete);
        using var reader=new StreamReader(stream);
        return reader.ReadToEnd();
    }
    static IntPtr privateDesk;
    static void Check(IntPtr hwnd) {
        Need(hwnd!=IntPtr.Zero && hwnd!=(IntPtr)65535,"invalid destination");
        uint tid=GetWindowThreadProcessId(hwnd,out int pid);
        Need(tid!=0 && pid==owner && owner>0,"not our client");
        var input=OpenInputDesktop(0,false,1);
        try { Need(Name(input)==active && Name(privateDesk)==desk && desk!=active,"input isolation changed"); }
        finally { if(input!=IntPtr.Zero) CloseDesktop(input); }
        bool found=false;
        Need(EnumDesktopWindows(privateDesk,(h,_)=>{
            if(h==hwnd && GetWindowThreadProcessId(h,out int p)==tid && p==owner) found=true;
            return true;
        },IntPtr.Zero) && found,"window absent from private desktop");
    }

    static void Gesture(IntPtr hwnd,string op,int x,int y) {
        Need(0<=x && x<Width && 0<=y && y<Height,"coordinates outside private client");
        Exception failure=null;
        var worker=new Thread(()=>{
            try {
                // This thread has no windows. It joins the private desktop, never activates it.
                Check(hwnd);
                Need(SetThreadDesktop(privateDesk),"private thread binding refused");
                void Send(uint m,int w,int l) {
                    Check(hwnd);
                    Need(Name(GetThreadDesktop(GetCurrentThreadId()))==desk,"wrong thread desktop");
                    if(!PostMessageW(hwnd,m,(IntPtr)w,(IntPtr)l)) throw new Win32Exception();
                    File.AppendAllText(folder+"/input.csv",$"{sent},{clock.ElapsedMilliseconds},{op},{x},{y},{m},{w},{l},{owner}\n");
                }
                void Key(int vk,int hold) {
                    int flags=1 | ((int)MapVirtualKeyW((uint)vk,0)<<16);
                    Send(0x100,vk,flags);
                    if(hold>0) Thread.Sleep(hold);
                    Send(0x101,vk,flags|unchecked((int)0xc0000000));
                }
                int pos=x+(y<<16);
                if(op=="key") {
                    Need(new[]{27,32,48,49,50,51,52,53,54,55,56,57,66,67,68,69,70,71,77,81,82,83,84,86,88,90,112,119}.Contains(x),"key not allowed");
                    Key(x,47);
                } else {
                    // Inactive Y3 reports an off-screen system cursor. Send the two
                    // 12-bit client coordinates over unbound LOCAL game keys. The
                    // map decodes them, button transitions still come from Y3.
                    if(op=="cursor" || op=="tap" || op=="rmb") {
                        Key('P',0);
                        foreach(int v in new[]{x,y})
                            for(int shift=9;shift>=0;shift-=3) Key("HIJKLNOU"[(v>>shift)&7],0);
                    }
                    uint msg=op switch {
                        "move" or "drag" or "cursor" => 0x200, "left" or "tap"=>0x201, "right" or "rmb"=>0x204,
                        "hold"=>0x207, "lift"=>0x208, _=>throw new InvalidOperationException("unknown gesture")
                    };
                    if(msg==0x201 || msg==0x204 || op=="hold") { Send(0x200,0,pos); Thread.Sleep(45); }
                    Send(msg,op switch {"left" or "tap"=>1,"right" or "rmb"=>2,"hold" or "drag"=>16,_=>0},pos);
                    if(msg==0x201 || msg==0x204) { Thread.Sleep(45); Send(msg+1,0,pos); }
                }
            } catch(Exception err) {failure=err;}
        });
        worker.Start();
        worker.Join();
        if(failure!=null) throw failure;
    }
    static readonly Rectangle Full=new(0,0,Width,Height);
    static readonly Rectangle Stamp=new(312,30,450,15);
    static readonly Rectangle Battle=new(1490,520,650,296);
    static Rectangle Area(int shot) => shot switch {
        2 => new(1370,625,752,360),   // inventory tooltip
        3 => new(1820,764,740,386),   // socket price + top petal
        4 => new(1400,435,298,340),   // two structures and their labels
        5 => new(1170,515,232,285),   // recentered hero
        6 => new(1450,432,510,400),   // first strike and target
        _ => Full
    };
    static int burst, passive;
    static long next;
    static void Capture(IntPtr hwnd,string id,int shot,Rectangle box) {
        Check(hwnd);
        long start=clock.ElapsedMilliseconds;
        using var b=new Bitmap(Width,Height,PixelFormat.Format24bppRgb);
        using(var g=Graphics.FromImage(b)) {
            var dc=g.GetHdc();
            try {Need(PrintWindow(hwnd,dc,3),"PrintWindow");}
            finally {g.ReleaseHdc(dc);}
        }
        long sampled=clock.ElapsedMilliseconds;
        string file=Path.Combine(folder,id+".png");
        if(box==Full) b.Save(file,ImageFormat.Png);
        else {
            using var tile=b.Clone(box,b.PixelFormat);
            using var stamp=b.Clone(Stamp,b.PixelFormat);
            tile.Save(file,ImageFormat.Png);
            stamp.Save(Path.Combine(folder,id+"-stamp.png"),ImageFormat.Png);
        }
        File.AppendAllText(folder+"/windows.csv",$"{id},{shot},{start},{sampled},{clock.ElapsedMilliseconds},{box.X},{box.Y},{box.Width},{box.Height},{Width},{Height}\n");
    }
    public static void Poll(IntPtr hwnd,int shot,int w,int h) {
        if(desk==null) {
            var session=Read(folder+"/90.session");
            var names=Regex.Match(session,@"PRIVATE (Abyss30_[0-9a-f]{32}) input=(\S+).*?\bpid=(\d+)",RegexOptions.Singleline);
            Need(names.Success,"missing private Job identity");
            desk=names.Groups[1].Value; active=names.Groups[2].Value; owner=int.Parse(names.Groups[3].Value);
            privateDesk=OpenDesktopW(desk,0,false,0x81);
            Need(privateDesk!=IntPtr.Zero,"private desktop access");
            File.AppendAllText(folder+"/90.session","driver=private-scene-directed-messages no-global-input nosound=1\n");
        }
        Check(hwnd);
        Need(w==Width && h==Height,"client mismatch");
        foreach(var client in Process.GetProcessesByName("Game_x64h"))
            using(client) Need(client.Id==owner,"another Y3 client appeared");
        var text=Read(logfile);
        foreach(Match m in Regex.Matches(text,@"LAB_INPUT (\d+) (\w+) (\d+) (\d+)\b")) {
            int seq=int.Parse(m.Groups[1].Value);
            if(seq<=sent) continue;
            Need(seq==sent+1 && seq<=150,"gesture sequence");
            sent=seq;
            Gesture(hwnd,m.Groups[2].Value,int.Parse(m.Groups[3].Value),int.Parse(m.Groups[4].Value));
        }
        bool legacy=text.Contains("RD_BEGIN mode=legacy ");
        if(shot!=lastShot) {
            Need(shot==lastShot+1,"missed screenshot");
            next=clock.ElapsedMilliseconds+350;
            Capture(hwnd,$"w{shot}",shot,text.Contains("RD_BEGIN mode=fast ")?Area(shot):Full);
            lastShot=shot;
        } else if(legacy && clock.ElapsedMilliseconds>=next) {
            next=clock.ElapsedMilliseconds+350;
            Capture(hwnd,$"p{++passive:D3}",shot,Full);
        } else if(!legacy && shot==5 && text.Contains("RD_TICK i=") && !text.Contains("RD_BOX shot=6 ")) {
            Capture(hwnd,$"b{++burst:D3}",shot,Battle);
        }
    }
    static int Main(string[] args) {
        try {
            if(args.Length==1 && args[0]=="--self-test") return SelfTest();
            Need(args.Length==2 || (args.Length==3 && args[2]=="--endurance"),"need run folder and digest");
            folder=Path.GetFullPath(args[0]);
            string dir=Path.Combine(folder,"AbyssV02_90"), map=dir+"/maps/EntryMap";
            logfile=map+"/script/.log/lua_player01_test_account1.log";
            Need(Regex.IsMatch(Path.GetFileName(folder),@"^p0_[0-9a-f]{16}$") &&
                 !File.Exists(folder+"/90.session") && Directory.GetFileSystemEntries(map+"/script/.log").Length==0,"fresh copy required");
            string gmp=Directory.GetFiles(map,"*.gmp").Single();
            Need(Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(gmp)))==args[1],"build changed");
            string level=Path.GetFileNameWithoutExtension(gmp);
            Need(Regex.IsMatch(level,@"^[0-9]+$"),"level id");
            Environment.SetEnvironmentVariable("__COMPAT_LAYER","RunAsInvoker");
            Private30.Run(dir,level,args.Length==3);
            return 0;
        } catch(Exception err) { Console.Error.WriteLine(err); return 1; }
        finally {
            if(privateDesk!=IntPtr.Zero) {
                if(!CloseDesktop(privateDesk)) throw new InvalidOperationException("driver desktop cleanup");
                if(File.Exists(folder+"/90.session")) File.AppendAllText(folder+"/90.session","driverDesktopClosed=True\n");
            }
        }
    }
}
