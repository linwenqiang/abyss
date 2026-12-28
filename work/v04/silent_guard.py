"""Require in-memory mixing and disable Y3 playback on the isolated process only."""
import os

def silent(name, source):
    os.environ['ABYSS_TEST_SILENT']='1'
    if name!='Private30.cs':
        return source
    marker='        if(!CreateProcessW(Game,cmd,'
    assert source.count(marker)==1 and 'mix.Start(track,true)' in source
    return source.replace(marker,'''        Need(Environment.GetEnvironmentVariable("ABYSS_TEST_SILENT")=="1","audio isolation");
        cmd.Replace("release@true,","release@true,lua_abyss_silent@1,");
        Need(cmd.ToString().Contains("-nosound ") && cmd.ToString().Contains("lua_abyss_silent@1,"),"silent game args");
        Log("AUDIO_OFF -nosound lua_abyss_silent=1 ABYSS_TEST_SILENT=1 mixer=memory");
'''+marker)
