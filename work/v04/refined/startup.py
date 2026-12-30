"""Keep desktop, PID, active-input and job validation. Begin sampling before Lua READY."""
def instrument(name,source):
    if name=='Window.cs':
        return source.replace('TotalSeconds<11.4','TotalSeconds<30').replace('public bool Recording =>','public int Frames => count; public bool Recording =>')
    if name!='Private30.cs':return source
    def sub(a,b):
        nonlocal source
        assert source.count(a)==1,a
        source=source.replace(a,b)
    sub('if(client!=IntPtr.Zero && File.Exists(log)){','if(client!=IntPtr.Zero && (launch!=null || File.Exists(log))){')
    sub('if(stress)text=stressTrace.Read(log);','if(!File.Exists(log)) text=""; else if(stress)text=stressTrace.Read(log);')
    sub('if(text.Contains("READY round=")){','if(launch!=null || text.Contains("READY round=")){')
    sub('if(text.Contains("LIVING_BEGIN") && !text.Contains("LIVING_END"))','''if(launch!=null && (readyMs<0 || clock.ElapsedMilliseconds-readyMs<3200)){
                            int prior=movie.Frames;
                            movie.Frame(client);
                            Need(movie.Frames==prior+1,"cold recording duration");
                            File.AppendAllText(Path.Combine(Path.GetDirectoryName(dir),"states.csv"),
                                $"{prior},{clock.ElapsedMilliseconds},{text.Contains("BOOT V0.20")},{text.Contains("READY round=1")},{text.Contains("HUD_COMMITTED")}\\n");
                        }else if(text.Contains("LIVING_BEGIN") && !text.Contains("LIVING_END"))''')
    sub('if(readyMs<0)readyMs=clock.ElapsedMilliseconds;', 'if(readyMs<0 && text.Contains("READY round=1"))readyMs=clock.ElapsedMilliseconds;')
    sub('if(clock.ElapsedMilliseconds-readyMs>=5500','if(readyMs>=0 && clock.ElapsedMilliseconds-readyMs>=5500')
    sub('Thread.Sleep(movie.Recording ? 0 : 60);','Thread.Sleep(movie.Recording && (readyMs<0 || clock.ElapsedMilliseconds-readyMs<3200) ? 0 : 60);')
    return source