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
 // A multi-minute stress run can write several MB. Do not re-decode the entire trace at every desktop scan.
 sealed class StressTrace{
    long position;
    string pending="";
    readonly StringBuilder events=new StringBuilder();
    public string Read(string path){
        using var file=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete);
        Need(file.Length>=position,"stress log was truncated");
        file.Position=position;
        using var reader=new StreamReader(file);
        var content=pending+reader.ReadToEnd();
        position=file.Position;
        var lines=content.Split('\n');
        pending=lines[lines.Length-1];
        for(int i=0;i<lines.Length-1;i++){
            var line=lines[i];
            Need(!line.Contains("FRAME_ERROR") && !line.Contains("HUD_ERROR") &&
                !line.Contains("PANEL_ERROR") && !line.Contains("[error]"),"stress scene failed");
            if(line.Contains("READY round=") || line.Contains("STRESS_LOAD ") || line.Contains("STRESS_CLEAN ") ||
                line.Contains("P0SHOT ") || line.Contains("ISOLATED_COMPLETE"))events.AppendLine(line);
        }
        return events.ToString();
    }
 }
 // Verify the actual .cmd and obtain its arguments from a disposable copy of the launcher.
 // Only the Start-Process call is redirected. Y3 itself always starts through the suspended, job-bound path below.
 [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr process,out uint code);
 static string ReadLaunchRequest(string dir,string level,string[] digests,IntPtr job,IntPtr previous,string active,ref SI si){
    var root=Path.GetDirectoryName(dir);
    var entry=Path.Combine(root,"Play.cmd");
    var relay=Path.Combine(root,"QuitSession.ps1");
    var request=Path.Combine(root,"launch.txt");
    Need(Path.GetFileName(dir)=="AbyssV013_9305" && !File.Exists(request),"invalid launch copy");
    Need(dir.IndexOfAny(new[]{'\"','%','!','&','|','<','>','^','@',','})<0,"unsafe path");
    Need(Hash(entry)==digests[0] && Hash(relay)==digests[1],"launcher changed");
    Need(Name(previous)==active && InputName()==active && Members(job).Count==0,"invalid launch isolation");
    var shell=Path.Combine(Environment.SystemDirectory,"cmd.exe");
    var command=new StringBuilder("\""+shell+"\" /d /s /c \"\""+entry+"\"\"");
    PI probe=new PI();
    bool assigned=false;
    try{
        if(!CreateProcessW(shell,command,IntPtr.Zero,IntPtr.Zero,false,0x08000204,IntPtr.Zero,root,ref si,out probe))
            throw new Win32Exception(Marshal.GetLastWin32Error());
        assigned=AssignProcessToJobObject(job,probe.h);
        Need(assigned && Members(job).Contains(probe.pid) && InputName()==active,"launcher job");
        Need(ResumeThread(probe.t)!=0xffffffff,"launcher resume");
        var clock=Stopwatch.StartNew();
        int scans=0;
        bool finished=false;
        while(true){
            if(finished)Thread.Sleep(30);
            uint state=finished?0:WaitForSingleObject(probe.h,30);
            var members=Members(job);
            int work=0;
            Need(InputName()==active && EnumDesktopWindows(previous,delegate(IntPtr window,IntPtr context){
                int pid;GetWindowThreadProcessId(window,out pid);
                if(members.Contains(pid))work++;
                return true;
            },IntPtr.Zero) && work==0,"launcher desktop leak or inspection failed");
            scans++;
            Need(clock.ElapsedMilliseconds<30000 && (state==0 || state==258),"launcher wait");
            if(!finished && (state==0 || !members.Contains(probe.pid))){
                Need(WaitForSingleObject(probe.h,0)==0,"live launcher lost job");
                Need(GetExitCodeProcess(probe.h,out var exitCode),"launcher exit status");
                Log("PLAY processExit="+exitCode+" activeAtExit="+members.Count+" scans="+scans+" workWindows="+work);
                Need(exitCode==0,"command file failed");
                // The shell may have just exited while a console helper is still leaving the job.
                CloseHandle(probe.t);CloseHandle(probe.h);
                probe.t=IntPtr.Zero;probe.h=IntPtr.Zero;
                finished=true;
            }
            if(finished && members.Count==0)break;
        }
        Log("PLAY cmdPid="+probe.pid+" workWindows=0 scans="+scans+" entry=Play.cmd");
    }finally{
        if(probe.h!=IntPtr.Zero){
            if(!assigned)TerminateProcess(probe.h,1);
            CloseHandle(probe.h);CloseHandle(probe.t);
        }
    }
    var values=File.ReadAllLines(request);
    Need(values.Length==5 && values[0]==Game && values[1]==Path.GetDirectoryName(Game)
         && values[3]=="RunAsInvoker" && values[4]==root,"unexpected deployment parameters");
    var prefix="--dx11 --start=Python --python-args=\"type@editor_game,subtype@editor_game,editor_map_path@"+dir+
        ",level_id@"+level+",release@true,lua_abyss_quit@";
    var suffix=",lua_dummy@sp ce\" --plugin-config=Plugins-PyQt";
    var args=values[2];
    Need(args.Length==prefix.Length+32+suffix.Length && args.StartsWith(prefix,StringComparison.Ordinal)
        && args.EndsWith(suffix,StringComparison.Ordinal)
        && Guid.TryParseExact(args.Substring(prefix.Length,32),"N",out _),"unexpected Y3 launch request");
    Need(Members(job).Count==0 && InputName()==active && Process.GetProcessesByName("Game_x64h").Length==0,
        "client or desktop changed");
    Log("PLAY Native-9305 map="+Path.GetFileName(dir)+" level="+level+" RunAsInvoker=true relay=Start-Process");
    return args;
 }
 public static void Run(string dir,string Level,bool endurance=false,bool stress=false,string[] launch=null){
    Need(!new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator),"ordinary user only");
    // Queue before allocating a private desktop. The existing second check closes the launch race.
    while(true) {
        bool busy=false;
        foreach(var p in Process.GetProcesses()) {
            using(p) {
                string name=p.ProcessName;
                if(name.Equals("Game_x64h",StringComparison.OrdinalIgnoreCase) ||
                   name.StartsWith("Y3",StringComparison.OrdinalIgnoreCase))busy=true;
            }
        }
        if(!busy)break;
        Thread.Sleep(20000);
    }
    Need(Name(GetProcessWindowStation())=="WinSta0","non-interactive station");
    session=Path.Combine(Path.GetDirectoryName(dir),launch==null?Path.GetFileName(dir).Substring("AbyssV02_".Length)+".session":"9305.session");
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
        if(launch!=null){
            var request=ReadLaunchRequest(dir,Level,launch,job,previous,active,ref si);
            Need(Name(d)==desk && InputName()==active && Members(job).Count==0,"private launch check");
            if(launch[2]=="--check-9305")return;
            si.desktop="WinSta0\\"+desk;
            cmd=new StringBuilder("\""+Game+"\" -nosound "+request);
        }
        if(!CreateProcessW(Game,cmd,IntPtr.Zero,IntPtr.Zero,false,0x08000204,IntPtr.Zero,Path.GetDirectoryName(Game),ref si,out pi))
            throw new Win32Exception(Marshal.GetLastWin32Error());
        bound=AssignProcessToJobObject(job,pi.h);
        Need(bound && Members(job).Contains(pi.pid) && InputName()==active,"cannot isolate child");
        Log("pid="+pi.pid+" input=internal-scene-only");
        Need(ResumeThread(pi.t)!=0xffffffff,"cannot start");
        var log=Path.Combine(dir,@"maps\EntryMap\script\.log\lua_player01_test_account1.log");
        var clock=Stopwatch.StartNew();
        bool done=false;
        int observedShot=0;
        long memoryAt=0,readyMs=-1;
        var stressTrace=stress?new StressTrace():null;
        var memoryPath=Path.Combine(Path.GetDirectoryName(dir),"memory.csv");
        if(stress)File.WriteAllText(memoryPath,"elapsedMs,loads,cleans,privateBytes,workingSetBytes,handles\n");
        // A normal four-wave run includes the full preparation and rest clocks.
        using var movie=new Window.Movie();
        while(clock.Elapsed.TotalSeconds<(endurance||stress?300:130)){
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
                if(stress)text=stressTrace.Read(log);
                else using(var f=new FileStream(log,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete))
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
                        int shots=text.Split(battle?"P1REQ ":"P0SHOT ").Length-1;
                        // 性能局只在收到新截图请求时编码双源 PNG，帧间隔统计区间不采图。
                        if(text.Contains("LIVING_BEGIN") && !text.Contains("LIVING_END"))
                            movie.Frame(client);
                        else if((!stress || shots>observedShot) && (!battle || (text.Contains("P1BEGIN") && !text.Contains("P1END"))))
                            Window.Poll(client,shots,c.right,c.bottom);
                        observedShot=shots;
                        if(stress && clock.ElapsedMilliseconds>=memoryAt){
                            using var process=Process.GetProcessById(pi.pid);
                            long ms=clock.ElapsedMilliseconds;
                            int loads=text.Split("STRESS_LOAD ").Length-1,cleans=text.Split("STRESS_CLEAN ").Length-1;
                            File.AppendAllText(memoryPath,$"{ms},{loads},{cleans},{process.PrivateMemorySize64},{process.WorkingSet64},{process.HandleCount}\n");
                            memoryAt=ms+400;
                        }
                    }
                    if(launch!=null){
                        if(readyMs<0)readyMs=clock.ElapsedMilliseconds;
                        Need(!text.Contains("[error]"),"release script reported a runtime error");
                        if(clock.ElapsedMilliseconds-readyMs>=5500 && text.Contains("BOOT V0.13") &&
                           text.Contains("Native-9305") && text.Contains("READY round=1") && text.Contains("wood=8 wave=1 prep=24")){
                            Log("PLAY verified=Native-9305 round=1 wood=8 prep=24");
                            done=true;break;
                        }
                    }else if(text.Contains("ISOLATED_COMPLETE")){done=true;break;}
                }
            }
            Thread.Sleep(movie.Recording ? 0 : 60);
        }
        Need(done&&max>0&&scans>0,"no complete scene");
    }catch(Exception ex){Log("STOP "+ex.Message);throw;}finally{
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
