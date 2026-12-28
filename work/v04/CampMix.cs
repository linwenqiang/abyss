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

    readonly List<Voice> voices=new List<Voice>();
    class Voice { public double[] clip; public double index,speed,gain; public int layer,fade=-1; public string key; }

    long clock;
    bool camp;
    volatile bool stop;
    Thread worker;
    public int Peak {get; private set;}
    public int Blocks {get; private set;}
    public string State {get; private set;}="idle";
    // Samples are 48 kHz PCM16 masters. Low-pass before conversion to the 9601 output rate.
    readonly Random variation=new Random(412);
    readonly int[] limits={5,5,3,2};

    int rotation, duckHold, emberAt;
    double duck;
    public double MinimumGain {get;private set;}=1;
    public int Hits {get;private set;}
    public int Warnings {get;private set;}
    long hitAt=-100000;
    public void Load(string path){
        foreach(string key in new[]{"bell","bellb","blast","breakwall","build","burst","camp","charge","cut","death","deathb","eel","eelb","ember","expose","fan","fin","finb","fuse","hit1","hit2","hit3","injury","injuryb","insert","line","lose","ore","overload","ram","shot","shotb","slot","snap","snapb","warning","wave","win","wood","woodb"}){
            var bytes=File.ReadAllBytes(Path.Combine(path,key+".wav"));
            if(System.Text.Encoding.ASCII.GetString(bytes,0,4)!="RIFF" ||
               System.Text.Encoding.ASCII.GetString(bytes,8,8)!="WAVEfmt " ||
               BitConverter.ToInt16(bytes,20)!=1 || BitConverter.ToInt16(bytes,22)!=1 ||
               BitConverter.ToInt32(bytes,24)!=48000 || BitConverter.ToInt16(bytes,34)!=16 ||
               System.Text.Encoding.ASCII.GetString(bytes,36,4)!="data" ||
               BitConverter.ToInt32(bytes,40)!=bytes.Length-44)throw new InvalidDataException(key);
            int n=(bytes.Length-44)/2;
            double[] dst=new double[n/2], taps=new double[41];
            for(int j=-20;j<=20;j++)taps[j+20]=(j==0?.45:Math.Sin(Math.PI*.45*j)/(Math.PI*j))*(.5+.5*Math.Cos(Math.PI*j/20));
            for(int i=0;i<dst.Length;i++){
                for(int j=-20;j<=20;j++){
                    int k=i*2+j;
                    if(key=="camp") k=(k+n)%n;
                    if(k>=0 && k<n) dst[i]+=taps[j+20]*BitConverter.ToInt16(bytes,44+k*2)/32768.0;
                }
            }
            bank[key]=dst;
        }

    }
    public static bool Warning(string key)=>key=="warning"||key=="line"||key=="fan";
    public void Cue(string key){
        if(key=="camp"){
            camp=true;clock=0;voices.Clear();duck=duckHold=rotation=0;hitAt=-100000;
            emberAt=Rate;return;
        }
        if(key=="cancel"){
            foreach(var v in voices)if(Warning(v.key)&&v.fade<0)v.fade=Rate/40;
            return;
        }
        bool warning=Warning(key), danger=warning||key=="injury"||key=="fuse"||key=="breakwall"||key=="cut";
        bool interaction=key=="ore"||key=="wood"||key=="slot"||key=="insert"||key=="build";
        int layer=danger?0:interaction||key=="win"||key=="lose"||key=="wave"?2:key=="ember"?3:1;
        if(key=="hurt"){
            if(clock-hitAt<Rate/10)return;
            hitAt=clock;Hits++;
        }
        string asset=key;
        double speed=danger||key=="win"||key=="lose"?1:.978+.044*variation.NextDouble();
        if(key=="hurt")asset="hit"+(1+rotation++%3);
        else if(bank.ContainsKey(key+"b")&&variation.Next(2)==1)asset+="b";
        if(!bank.TryGetValue(asset,out var clip))return;
        double gain=key switch {
            "shot"=>.074,"hurt"=>.118,"wood"=>.083,"ember"=>.058,
            "fin" or "bell" or "eel" or "charge"=>.106,
            "blast" or "burst" or "ram" or "cut" or "expose"=>.236,
            "wave"=>.133,"overload"=>.147,"win" or "lose"=>.243,
            _=>danger?.226:.162
        };
        if(key=="shot"||key=="hurt"||key=="fin")gain*=.83+.29*variation.NextDouble();
        if(warning)Warnings++;
        if(danger)duckHold=Rate/4;
        if(key=="win"||key=="lose")foreach(var v in voices)if(v.fade<0)v.fade=Rate/40;
        // Retire on a short ramp. The reserved warning voice cannot be stolen by a lesser cue.
        int count=0;
        Voice first=null;
        foreach(var v in voices){
            if(v.layer!=layer||v.fade>=0)continue;
            if(danger&&v.key==key){v.fade=Rate/40;continue;}
            count++;
            if(first==null&&!Warning(v.key))first=v;
        }
        if(count>=limits[layer]&&first!=null)first.fade=Rate/40;
        voices.Add(new Voice{clip=clip,key=key,layer=layer,gain=gain,speed=speed});
    }

    public short[] Render(){
        var data=new short[Block];
        for(int i=0;i<Block;i++){
            if(duckHold>0){duck=Math.Min(1,duck+1.0/(Rate*.020));duckHold--;}
            else duck=Math.Max(0,duck-1.0/(Rate*.200));
            double atten=Math.Pow(10,-.2*duck);
            MinimumGain=Math.Min(atten,MinimumGain);
            double sample=0;
            if(camp){
                var airLoop=bank["camp"];
                sample=airLoop[clock%airLoop.Length]*.065*Math.Min(1,clock/(Rate*.44))*atten;
                if(clock>=emberAt){Cue("ember");emberAt+=(int)(Rate*(2.1+variation.NextDouble()*2.3));}
            }
            clock++;
            for(int n=voices.Count-1;n>=0;n--){
                var v=voices[n];
                if(v.layer==0)duckHold=Rate/4;
                int j=(int)v.index;
                double value=v.clip[j]+(v.index-j)*(v.clip[Math.Min(j+1,v.clip.Length-1)]-v.clip[j]);
                sample+=value*v.gain*(v.layer==1||v.layer==3?atten:1)*(v.fade<0?1:v.fade/(Rate*.025));
                v.index+=v.speed;
                if(v.index>=v.clip.Length || (v.fade>=0 && --v.fade==0))voices.RemoveAt(n);
            }
            data[i]=(short)(17200*Math.Tanh(sample*3));
            Peak=Math.Max(Peak,Math.Abs((int)data[i]));
        }
        return data;
    }

    public void Start(string path,bool silent){
        silent |= Environment.GetEnvironmentVariable("ABYSS_TEST_SILENT")=="1";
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
            if(!silent){
            var format=new Format{type=1,channels=1,rate=Rate,bytes=Rate*2,align=2,bits=16};
            Check(waveOutOpen(out h,0xffffffff,ref format,IntPtr.Zero,IntPtr.Zero,0));
            State="opened";
            for(int i=0;i<Buffers;i++){
                headers[i]=Marshal.AllocHGlobal(size);
                data[i]=Marshal.AllocHGlobal(Block*2);
                Marshal.StructureToPtr(new Header{data=data[i],length=Block*2},headers[i],false);
                Check(waveOutPrepareHeader(h,headers[i],size));prepared++;
            }
            }else State="memory";
            while(!stop && !File.Exists(path)) Thread.Sleep(20);
            if(stop)return;
            using(var file=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)){
                string key="";
                while(!stop){
                    int i=Blocks%Buffers;
                    if(!silent && (Marshal.PtrToStructure<Header>(headers[i]).flags&16)!=0){Thread.Sleep(3);continue;}
                    for(int j=0;j<512;j++){
                        int c=file.ReadByte();
                        if(c<0)break;
                        if(c==10){Cue(key);key="";}
                        else if(c>=97 && c<=122 && key.Length<12)key+=(char)c;
                    }
                    var pcm=Render();
                    if(silent){Blocks++; Thread.Sleep(20); continue;}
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
