# Check the actual Inspect routine with a non-visible, non-elevated child. No game code.
from pathlib import Path
import subprocess
home=Path(__file__).resolve().parent
common=r'''
    [DllImport("user32.dll", CharSet=CharSet.Unicode)]
    static extern IntPtr CreateWindowExW(uint ex,string cls,string name,uint style,int x,int y,int w,int h,IntPtr parent,IntPtr menu,IntPtr hinst, IntPtr param);
    [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr hwnd);
    static int Main(string[] args) {
        if(new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator))return 10;
        if(args.Length==1 && args[0]=="private"){
            for(int j=0;j<15;++j) {
                IntPtr w=CreateWindowExW(0,"STATIC","art-test",0,0,0,1,1,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero);
                if(w==IntPtr.Zero)return 11;
                Thread.Sleep(40);
                DestroyWindow(w);
            }
            return 0;
        }
        string n="DryArt"+Guid.NewGuid().ToString("N");
        IntPtr original=GetThreadDesktop(GetCurrentThreadId());
        string prev=Name(original);
        IntPtr d=CreateDesktopW(n,IntPtr.Zero,IntPtr.Zero,0,0x43,IntPtr.Zero);
        int empty=-1,found=0;
        var pi=new ProcessInfo();
        string result="OK";
        try {
            Need(d!=IntPtr.Zero,"no desktop");
            Inspect(original,prev,0,new HashSet<int>(),ref empty);
            Inspect(d,n,0,null,ref empty);
            var si=new Startup{cb=Marshal.SizeOf(typeof(Startup)),desktop="WinSta0\\"+n};
            string path=Assembly.GetExecutingAssembly().Location;
            Need(CreateProcessW(path,new StringBuilder("\""+path+"\" private"),IntPtr.Zero,IntPtr.Zero,false,0,IntPtr.Zero,Path.GetDirectoryName(path),ref si,out pi),"child");
            bool negative=false;
            while(WaitForSingleObject(pi.process,12)==WaitTimeout){
                Inspect(original,prev,pi.pid,new HashSet<int>{pi.pid},ref empty);
                found+=Inspect(d,n,pi.pid,null,ref empty);
                if(!negative && found>0){
                    try{Inspect(d,n,pi.pid,new HashSet<int>{pi.pid},ref empty);}
                    catch(InvalidOperationException ex){negative=ex.Message.Contains("escaped");}
                }
            }
            Need(found>0 && negative,"missing live/negative checks");
            Console.WriteLine("detected="+found+" rejected-wrong-desktop="+negative+" empty="+empty+" station="+prev);
        }catch(Exception e){result=e.Message;Console.WriteLine(e.ToString());}
        finally{
            if(pi.process!=IntPtr.Zero){WaitForSingleObject(pi.process,2000);CloseHandle(pi.thread);CloseHandle(pi.process);}
            if(!CloseDesktop(d))result="close failed";
        }
        Console.WriteLine(result);
        return result=="OK"?0:1;
    }
}
'''
for key in ['qa','qa2']:
    source=(home/key/'Capture.cs').read_text('utf-8-sig')
    # Leave only the native declarations and Inspect, no launch or game paths.
    source=source.split('    const string Root')[0]+'    const uint WaitTimeout=258;\n'+source[source.index('    [StructLayout'):source.index('    static StreamWriter')]+source[source.index('    static void Need'):source.index('    static void Safe')]+source[source.index('    internal static bool EmptyResult'):source.index('    static HashSet<int> Owned')]+common
    path=home/('Probe'+key+'.cs')
    path.write_text(source,encoding='utf8')
    subprocess.run([r'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe','/nologo','/target:exe','/platform:x64','/out:'+str(path.with_suffix('.exe')),str(path)],check=True)
    print('probe',key,flush=True)
    r=subprocess.run([str(path.with_suffix('.exe'))],timeout=6)
    if key=='qa2':assert not r.returncode
