"""Add a silent copy of the shipping PCM worker to a disposable probe only."""
from pathlib import Path
import shutil

def instrument(folder,name,source,bench=False):
    if name=='Probe.csproj':
        shutil.copyfile(Path(__file__).with_name('CampMix.cs'),folder/'CampMix.cs')
        return source.replace('Private30.cs;Window.cs','Private30.cs;Window.cs;CampMix.cs')
    if name!='Private30.cs':
        return source
    if bench:
        source=source.replace('release@true,lua_dummy','release@true,lua_abyss_quit@'+'a'*32+',lua_dummy')
    start='        var clock=Stopwatch.StartNew();\n        bool done=false;'
    end='        Need(done&&max>0&&scans>0,"no complete scene");'
    assert source.count(start)==1 and source.count(end)==1
    return source.replace(start,r'''        using var mix=new CampMix();
        var token=System.Text.RegularExpressions.Regex.Match(cmd.ToString(),@"lua_abyss_quit@([a-f0-9]{32}),").Groups[1].Value;
        Need(token.Length==32,"missing session token");
        var track=Path.Combine(dir,"maps","EntryMap","script","abyss_mix_"+token+".txt");
        mix.Load(Path.Combine(Path.GetDirectoryName(dir),"samples"));
        mix.Start(track,true);
'''+start).replace(end,end+r'''
        mix.Dispose();
        using var cueReader=new StreamReader(new FileStream(track,FileMode.Open,FileAccess.Read,FileShare.ReadWrite));
        var cues=cueReader.ReadToEnd().Split('\n',StringSplitOptions.RemoveEmptyEntries);
        Log($"PCM silent state={mix.State} blocks={mix.Blocks} preMutePeak={mix.Peak} cues={cues.Length}");
        Need(cues[0]=="camp" && mix.State=="played" && mix.Blocks>10 && mix.Peak>0,"silent mix not running");''')
