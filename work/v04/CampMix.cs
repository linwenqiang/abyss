using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

// Per-launch PCM stream. No mixer control, system volume calls or child processes.
public sealed class CampMix : IDisposable {
    const int Rate=24000, Block=480, Buffers=3;
    [StructLayout(LayoutKind.Sequential, Pack=2)]
    struct Format {
        public ushort type, channels;
        public uint rate, bytes;
        public ushort align,bits,extra;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct Header {
        public IntPtr data;
        public uint length,recorded;
        public IntPtr user;
        public uint flags,loops;
        public IntPtr next,reserved;
    }
    [DllImport("winmm.dll")] static extern int waveOutOpen(out IntPtr h,uint id,ref Format f,IntPtr cb,IntPtr instance,uint flags);
    [DllImport("winmm.dll")] static extern int waveOutPrepareHeader(IntPtr h,IntPtr p,int size);
    [DllImport("winmm.dll")] static extern int waveOutWrite(IntPtr h,IntPtr p,int size);
    [DllImport("winmm.dll")] static extern int waveOutUnprepareHeader(IntPtr h,IntPtr p,int size);
    [DllImport("winmm.dll")] static extern int waveOutReset(IntPtr h);
    [DllImport("winmm.dll")] static extern int waveOutClose(IntPtr h);
    readonly Dictionary<string,double[]> bank=new Dictionary<string,double[]>();
    readonly Random rng=new Random(9601);
    readonly List<Voice> voices=new List<Voice>();
    class Voice { public double[] clip; public int index; }
    double air,swell;
    long clock;
    bool camp;
    volatile bool stop;
    Thread worker;
    public int Peak {get; private set;}
    public int Blocks {get; private set;}
    public string State {get; private set;}="idle";
    public CampMix(){
        Clip("shot",.145,740,125,.53,.10);
        Clip("wood",.15,285,172,.32,.095);
        Clip("build",.36,163,84,.24,.115);
        Clip("fin",.18,422,94,.7,.07);
        Clip("ram",.50,155,43,.55,.16);
        Clip("bell",.27,474,235,.17,.085);
        Clip("charge",.83,65,272,.42,.093,true);
        Clip("burst",.84,182,46,.66,.165);
        Clip("blast",.47,370,61,.80,.125);
        Clip("hurt",.12,186,87,.75,.065);
        Clip("death",.48,193,49,.52,.09);
        Clip("snap",.18,672,167,.42,.08);
        Clip("expose",.37,455,731,.18,.065);
    }
    void Clip(string name,double seconds,double start,double end,double hiss,double level,bool rise=false){
        var clip=bank[name]=new double[(int)(Rate*seconds)];
        double phase=0,low=0;
        for(int i=0;i<clip.Length;i++){
            double x=(double)i/clip.Length;
            phase+=2*Math.PI*(end+(start-end)*(rise?1-x*x:Math.Exp(-6*x)))/Rate;
            low+=(2*rng.NextDouble()-1-low)*(.32-.21*x);
            double body=.69*Math.Sin(phase)+.31*Math.Sin(phase*2.038);
            double env=(1-Math.Exp(-i/68.0))*(rise?x:Math.Exp(-4*x))*Math.Min(1,(1-x)*12);
            clip[i]=level*env*((1-hiss)*body+hiss*low*1.6);
        }
    }
    public void Cue(string key){
        if(key=="camp"){camp=true;clock=0;voices.Clear();return;}
        if(bank.TryGetValue(key,out var clip) && voices.Count<16) voices.Add(new Voice{clip=clip});
    }
    public short[] Render(){
        var data=new short[Block];
        for(int i=0;i<Block;i++){
            double sample=0;
            if(camp){
                air+=.041*(rng.NextDouble()*2-1-air);
                swell+=.016*(air-swell);
                double t=(double)clock++/Rate;
                sample=(air*.022+swell*.046)*(.77+.17*Math.Sin(t*.82)+.06*Math.Sin(t*1.3))*Math.Min(1,t*.65);
            }
            for(int n=voices.Count-1;n>=0;n--){
                var v=voices[n];
                sample+=v.clip[v.index++];
                if(v.index==v.clip.Length) voices.RemoveAt(n);
            }
            data[i]=(short)(10500*Math.Tanh(sample*3));
            Peak=Math.Max(Peak,Math.Abs((int)data[i]));
        }
        return data;
    }
    public void Start(string path,bool silent){
        worker=new Thread(()=>Pump(path,silent)){IsBackground=true};
        worker.Start();
    }
    static void Check(int result){if(result!=0) throw new IOException("MMRESULT "+result);}
    void Pump(string path,bool silent){
        IntPtr h=IntPtr.Zero;
        var headers=new IntPtr[Buffers];
        var data=new IntPtr[Buffers];
        int size=Marshal.SizeOf<Header>(),prepared=0;
        try{
            var format=new Format{type=1,channels=1,rate=Rate,bytes=Rate*2,align=2,bits=16};
            Check(waveOutOpen(out h,0xffffffff,ref format,IntPtr.Zero,IntPtr.Zero,0));
            State="opened";
            for(int i=0;i<Buffers;i++){
                headers[i]=Marshal.AllocHGlobal(size);
                data[i]=Marshal.AllocHGlobal(Block*2);
                Marshal.StructureToPtr(new Header{data=data[i],length=Block*2},headers[i],false);
                Check(waveOutPrepareHeader(h,headers[i],size));prepared++;
            }
            while(!stop && !File.Exists(path)) Thread.Sleep(20);
            if(stop)return;
            using(var file=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)){
                string key="";
                while(!stop){
                    int i=Blocks%Buffers;
                    if((Marshal.PtrToStructure<Header>(headers[i]).flags&16)!=0){Thread.Sleep(3);continue;}
                    for(int j=0;j<512;j++){
                        int c=file.ReadByte();
                        if(c<0)break;
                        if(c==10){Cue(key);key="";}
                        else if(c>=97 && c<=122 && key.Length<12)key+=(char)c;
                    }
                    var pcm=Render();
                    if(silent) Array.Clear(pcm,0,Block);
                    Marshal.Copy(pcm,0,data[i],Block);
                    Check(waveOutWrite(h,headers[i],size));Blocks++;
                }
            }
            State="played";
        } catch(Exception e){State=e.Message;}
        finally{
            if(h!=IntPtr.Zero)waveOutReset(h);
            for(int i=0;i<Buffers;i++){
                if(i<prepared)waveOutUnprepareHeader(h,headers[i],size);
                Marshal.FreeHGlobal(headers[i]);Marshal.FreeHGlobal(data[i]);
            }
            if(h!=IntPtr.Zero)waveOutClose(h);
        }
    }
    public void Dispose(){stop=true;worker?.Join();}
}
