// No game, visible window, desktop change or global input. Test the driver against
// an invisible STATIC that is created only after a worker joins a fresh desktop.
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Threading;

internal static partial class Window {
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr CreateDesktopW(
        string name,IntPtr device,IntPtr mode,uint flags,uint access,IntPtr sa);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr CreateWindowExW(
        int ex,string cls,string title,uint style,int x,int y,int width,int height,IntPtr parent,IntPtr menu,IntPtr instance,IntPtr arg);
    [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr w);
    [DllImport("user32.dll")] static extern bool PeekMessageW(IntPtr msg,IntPtr w,uint lo,uint hi,uint remove);
    static int SelfTest() {
        Need(!new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator),"ordinary user only");
        owner=Environment.ProcessId;
        desk="AbyssGuardTest_"+Guid.NewGuid().ToString("N");
        var input=OpenInputDesktop(0,false,1);
        try {active=Name(input);} finally {if(input!=IntPtr.Zero) CloseDesktop(input);}
        Need(active==Name(GetThreadDesktop(GetCurrentThreadId())) && active!=desk,"start desktop");
        var created=CreateDesktopW(desk,IntPtr.Zero,IntPtr.Zero,0,0x1ff,IntPtr.Zero);
        Need(created!=IntPtr.Zero,"test desktop");
        try {
            folder=Path.GetFullPath(Path.Combine("runs","guard_"+Guid.NewGuid().ToString("N")));
            Directory.CreateDirectory(folder);
            privateDesk=OpenDesktopW(desk,0,false,0x81);
            Need(Name(created)==desk && Name(privateDesk)==desk,"private name");
            Exception failure=null;
            var host=new Thread(()=>{
                try {
                    Need(SetThreadDesktop(created) && Name(GetThreadDesktop(GetCurrentThreadId()))==desk,"stub binding");
                    var h=CreateWindowExW(0,"STATIC","",0,0,0,120,80,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero);
                    Need(h!=IntPtr.Zero,"private STATIC");
                    try {
                        void Reject(Action test) {
                            try {test();} catch(InvalidOperationException) {return;}
                            throw new InvalidOperationException("invalid target accepted");
                        }
                        Check(h);
                        Reject(()=>Check(IntPtr.Zero));
                        Reject(()=>Check((IntPtr)65535));
                        owner++;
                        Reject(()=>Check(h));
                        owner--;
                        string saved=active;
                        active=desk;
                        Reject(()=>Check(h));
                        active=saved;
                        Gesture(h,"move",20,30);
                        var msg=Marshal.AllocHGlobal(128);
                        try {
                            Need(PeekMessageW(msg,h,0x200,0x200,1),"missing test message");
                            Need(Marshal.ReadIntPtr(msg,IntPtr.Size*3).ToInt64()==(20+(30<<16)),"wrong test coordinates");
                        } finally {Marshal.FreeHGlobal(msg);}
                    } finally {Need(DestroyWindow(h),"stub destroy");}
                } catch(Exception ex) {failure=ex;}
            });
            host.Start(); host.Join();
            if(failure!=null) throw failure;
        } finally {
            Need(CloseDesktop(created),"close private stub");
        }
        Console.WriteLine("PASS private desktop name, owner, inactive input, rejection x4, invisible WM_MOUSEMOVE receipt, stub disposal");
        return 0;
    }
}
