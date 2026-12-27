using System;
using System.IO;
using System.Text;
using System.Diagnostics;
using System.ComponentModel;
using System.Threading;
using System.Security.Principal;
using System.Security.Cryptography;
using System.Runtime.InteropServices;
using System.Collections.Generic;
using System.Reflection;
public static class Private30 {
    [DllImport("user32.dll")] static extern int GetWindowLongW(IntPtr h,int index);
    [DllImport("user32.dll")] static extern int SetWindowLongW(IntPtr h,int index,int value);
 const string Game=@"E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe";
 const string GameHash="E0EA7374EBF15DA0C45BF7572B66B8B60F9C988035ED1A065A2E22B0F920D6ED";
 [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]struct SI{
 public int cb; public string reserved,desktop,title;
 public int x,y,w,h,cx,cy,att,flags; public short show,len;
 public IntPtr buf,stdin,stdout,stderr;
 }
 [StructLayout(LayoutKind.Sequential)]struct PI{public IntPtr h,t;public int pid,tid;}
 [DllImport("user32.dll",SetLastError=true,CharSet=CharSet.Unicode)]static extern IntPtr CreateDesktopW(string name,IntPtr dev,IntPtr dm,int flags,uint access,IntPtr sa);
 [DllImport("user32.dll",SetLastError=true)]static extern bool CloseDesktop(IntPtr d);
 [DllImport("user32.dll")]static extern IntPtr GetThreadDesktop(uint tid);
 [DllImport("kernel32.dll")]static extern uint GetCurrentThreadId();
 [DllImport("user32.dll")]static extern IntPtr GetProcessWindowStation();
 [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern bool GetUserObjectInformationW(IntPtr h,int i,StringBuilder s,int n,out int needed);
 delegate bool Callback(IntPtr w,IntPtr a);
 [DllImport("user32.dll")]static extern bool EnumDesktopWindows(IntPtr d,Callback c,IntPtr a);
 [DllImport("user32.dll")]static extern uint GetWindowThreadProcessId(IntPtr w,out int pid);
 [DllImport("kernel32.dll",SetLastError=true,CharSet=CharSet.Unicode)]static extern bool CreateProcessW(string path,StringBuilder line,IntPtr pa,IntPtr ta,bool inherit,uint flags,IntPtr env,string dir,ref SI si,out PI pi);
 [DllImport("kernel32.dll")]static extern uint WaitForSingleObject(IntPtr h,uint time);
 [DllImport("kernel32.dll")]static extern bool CloseHandle(IntPtr h);
 [DllImport("kernel32.dll")]static extern bool TerminateProcess(IntPtr h,uint code);
 [StructLayout(LayoutKind.Sequential)] struct Rect{public int left,top,right,bottom;}
 [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr w,out Rect r);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern int GetWindowTextW(IntPtr w,StringBuilder buf,int len);
 [DllImport("user32.dll")]static extern bool IsWindowVisible(IntPtr w);
 static string session;
 static void Log(string s){Console.WriteLine(s);if(session!=null)File.AppendAllText(session,s+Environment.NewLine);}
 static void Need(bool b,string message){if(!b)throw new InvalidOperationException(message);}
 static string Name(IntPtr h){int n;var b=new StringBuilder(512);Need(GetUserObjectInformationW(h,2,b,1024,out n),"cannot identify desktop");return b.ToString();}
 [DllImport("kernel32.dll",SetLastError=true)]static extern IntPtr CreateJobObject(IntPtr sa,string name);
 [DllImport("kernel32.dll",SetLastError=true)]static extern bool AssignProcessToJobObject(IntPtr j,IntPtr p);
 [DllImport("kernel32.dll",SetLastError=true)]static extern bool TerminateJobObject(IntPtr j,uint code);
 [DllImport("kernel32.dll",SetLastError=true)]static extern uint ResumeThread(IntPtr h);
 [DllImport("kernel32.dll",SetLastError=true)]static extern bool SetInformationJobObject(IntPtr j,int cls,IntPtr info,uint size);
 static string Hash(string f){
  using(var h=SHA256.Create())using(var s=File.OpenRead(f))return BitConverter.ToString(h.ComputeHash(s)).Replace("-","");
 }
 [DllImport("user32.dll",SetLastError=true)] static extern IntPtr OpenInputDesktop(uint flags,bool inherit,uint access);
 [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h,out Rect rect);
 [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h,IntPtr after,int x,int y,int w,int height,uint flags);
 [DllImport("kernel32.dll")] static extern bool IsProcessInJob(IntPtr p,IntPtr job,out bool yes);
 [DllImport("kernel32.dll")] static extern bool QueryInformationJobObject(IntPtr j,int cls,IntPtr buf,int bytes,out int ret);
 static string InputName(){
    var h=OpenInputDesktop(0,false,1);
    Need(h!=IntPtr.Zero,"input desktop not accessible");
    try{return Name(h);}finally{CloseDesktop(h);}
 }
 static HashSet<int> Members(IntPtr job){
    IntPtr b=Marshal.AllocHGlobal(4096);
    try{
        int n;
        Need(QueryInformationJobObject(job,3,b,4096,out n),"cannot enumerate job");
        var result=new HashSet<int>();
        for(int i=0;i<Marshal.ReadInt32(b,4);i++)
            result.Add(Marshal.ReadIntPtr(b,8+i*IntPtr.Size).ToInt32());
        return result;
    }finally{Marshal.FreeHGlobal(b);}
 }
 static void Limit(IntPtr job,int cls,int size,int offset,int value){
    var buf=Marshal.AllocHGlobal(size);
    try{
        Marshal.Copy(new byte[size],0,buf,size);
        Marshal.WriteInt32(buf,offset,value);
        Need(SetInformationJobObject(job,cls,buf,(uint)size),"cannot restrict job: "+cls);
    }finally{Marshal.FreeHGlobal(buf);}
 }
 public static void Run(string dir,string Level,bool endurance=false){
    Need(!new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator),"ordinary user only");
    Need(Name(GetProcessWindowStation())=="WinSta0","non-interactive station");
    session=Path.Combine(Path.GetDirectoryName(dir),Path.GetFileName(dir).Substring("AbyssV02_".Length)+".session");
    var previous=GetThreadDesktop(GetCurrentThreadId());
    var active=InputName();
    Need(active==Name(previous),"unexpected input desktop");
    string desk="Abyss30_"+Guid.NewGuid().ToString("N");
    var d=CreateDesktopW(desk,IntPtr.Zero,IntPtr.Zero,0,0x1ff,IntPtr.Zero);
    Need(d!=IntPtr.Zero,"cannot create private desktop: "+Marshal.GetLastWin32Error());
    var job=IntPtr.Zero;
    PI pi=new PI();
    bool bound=false;
    int scans=0,max=0,leaks=0;
    try {
        Need(Name(d)==desk && desk!=active,"desktop identity");
        job=CreateJobObject(IntPtr.Zero,null);
        Need(job!=IntPtr.Zero,"job unavailable");
        Limit(job,9,IntPtr.Size==8?144:112,16,0x2000);
        // Deny desktop switching, system parameters, display changes, clipboard and outside handles.
        Limit(job,4,4,0,0xff);
        Need(Members(job).Count==0 && InputName()==active,"preflight");
        Log("PRIVATE "+desk+" input="+active+" UI=0xff job=kill-on-close");

        Need(Process.GetProcessesByName("Game_x64h").Length==0,"Y3 already running");
        Need(Hash(Game)==GameHash && Environment.GetEnvironmentVariable("__COMPAT_LAYER")=="RunAsInvoker","unknown client or launch policy");
        var si=new SI();
        si.cb=Marshal.SizeOf(si);si.desktop="WinSta0\\"+desk;
        var cmd=new StringBuilder("\""+Game+"\" -nosound --dx11 --start=Python --python-args=\"type@editor_game,subtype@editor_game,editor_map_path@"+dir+",level_id@"+Level+",release@true,lua_dummy@sp ce\" --plugin-config=Plugins-PyQt");
        if(!CreateProcessW(Game,cmd,IntPtr.Zero,IntPtr.Zero,false,0x08000204,IntPtr.Zero,Path.GetDirectoryName(Game),ref si,out pi))
            throw new Win32Exception(Marshal.GetLastWin32Error());
        bound=AssignProcessToJobObject(job,pi.h);
        Need(bound && Members(job).Contains(pi.pid) && InputName()==active,"cannot isolate child");
        Log("pid="+pi.pid+" input=internal-scene-only");
        Need(ResumeThread(pi.t)!=0xffffffff,"cannot start");
        var log=Path.Combine(dir,@"maps\EntryMap\script\.log\lua_player01_test_account1.log");
        var clock=Stopwatch.StartNew();
        bool done=false;
        // A normal four-wave run includes the full preparation and rest clocks.
        while(clock.Elapsed.TotalSeconds<(endurance?300:130)){
            Need(WaitForSingleObject(pi.h,0)==258,"Y3 exited before capture");
            var pids=Members(job);
            Need(pids.Contains(pi.pid) && InputName()==active,"lost isolation");
            Need(EnumDesktopWindows(previous,delegate(IntPtr h,IntPtr a){
                int id;GetWindowThreadProcessId(h,out id);
                if(pids.Contains(id))leaks++;
                return true;
            },IntPtr.Zero) && leaks==0,"desktop leak or inspection failed");
            int count=0;IntPtr client=IntPtr.Zero;
            EnumDesktopWindows(d,delegate(IntPtr h,IntPtr a){
                int id;uint tid=GetWindowThreadProcessId(h,out id);
                if(id!=pi.pid)return true;
                count++;
                Rect r;
                if(IsWindowVisible(h)&&GetClientRect(h,out r)&&r.right>700&&r.bottom>450)client=h;
                return true;
            },IntPtr.Zero);
            max=Math.Max(max,count);scans++;
            if(client!=IntPtr.Zero && File.Exists(log)){
                string text;
                using(var f=new FileStream(log,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete))
                using(var reader=new StreamReader(f))text=reader.ReadToEnd();
                Need(!text.Contains("FRAME_ERROR") && !text.Contains("HUD_ERROR") && !text.Contains("PANEL_ERROR"),"scene failed");
                if(text.Contains("READY round=")){
                    Rect c=default;int pid;
                    uint tid=GetWindowThreadProcessId(client,out pid);
                    bool found=false;
                    Need(pid==pi.pid && tid!=0 && Name(d)==desk && InputName()==active &&
                        EnumDesktopWindows(d,delegate(IntPtr h,IntPtr a){
                            int owner;
                            if(h==client && GetWindowThreadProcessId(h,out owner)==tid && owner==pi.pid)found=true;
                            return true;
                        },IntPtr.Zero) && found,"wrong capture window");
                    int style=GetWindowLongW(client,-16);
                    Need(style!=0 && GetClientRect(client,out c),"cannot inspect private client");
                    if((style & 0xcf0000)!=0 || c.right!=Window.Width || c.bottom!=Window.Height){
                        if((style & 0xcf0000)!=0)Need(SetWindowLongW(client,-16,(style & ~0xcf0000)|unchecked((int)0x80000000))!=0,"private border");
                        Need(SetWindowPos(client,IntPtr.Zero,0,0,Window.Width,Window.Height,0x4036),"private resize failed");
                    }
                    if(GetClientRect(client,out c) && c.right==Window.Width && c.bottom==Window.Height &&
                       (GetWindowLongW(client,-16)&0xcf0000)==0)
                    {
                        bool battle=text.Contains("P1ARM");
                        if(!battle || (text.Contains("P1BEGIN") && !text.Contains("P1END")))
                            Window.Poll(client,text.Split(battle?"P1REQ ":"P0SHOT ").Length-1,c.right,c.bottom);
                    }
                    if(text.Contains("ISOLATED_COMPLETE")){done=true;break;}
                }
            }
            Thread.Sleep(60);
        }
        Need(done&&max>0&&scans>0,"no complete scene");
    }finally{
        if(bound)TerminateJobObject(job,0);
        else if(pi.h!=IntPtr.Zero)TerminateProcess(pi.h,1);
        if(pi.h!=IntPtr.Zero){WaitForSingleObject(pi.h,6000);CloseHandle(pi.t);CloseHandle(pi.h);}
        bool empty=true;
        if(job!=IntPtr.Zero){
            for(int i=0;i<60 && Members(job).Count!=0;i++)Thread.Sleep(50);
            empty=Members(job).Count==0;
            CloseHandle(job);
        }
        bool closed=CloseDesktop(d);
        Log("scans="+scans+" privateWindows="+max+" workWindows="+leaks+" empty="+empty+" closed="+closed);
        Need(closed && empty,"desktop cleanup failed");
    }
 }
}
