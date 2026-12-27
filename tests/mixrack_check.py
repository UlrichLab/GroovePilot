"""Integration check with the real command parser and Live bridge, simulated Live/PlugShelf."""
import http.server, json, os, sys, tempfile, pathlib, threading, time, subprocess
from testset import make, Obj
from bridge import Bridge
song,engine=make()
test=engine.state()
targets=[t for t in test['tracks'] if t['name'] in ('Kick','Hi-Hats')]
offers=[dict(t,auto=True,slots=[{'live':'EQ Eight','set':{'Presence':[-2,'dB'],'PresFreq':[1786,'Hz']},'raw':{'Bands.3/ParameterA/Q':8},'macros':['Presence']}]) for t in targets]
built=[]
class Handler(http.server.BaseHTTPRequestHandler):
 def emit(self,r):
  data=json.dumps(r).encode(); self.send_response(200);self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data)
 def do_GET(self):
  assert self.path=='/api/rack/build'
  name=built[-1]
  self.emit(dict(running=False,result=dict(ok=True,devices=1,name=name,path='/x/Presets/Audio Effects/Audio Effect Rack/PlugShelf/'+name+'.adg')))
 def do_POST(self):
  body=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
  if self.path=='/api/mix/status':
   return self.emit(dict(busy=False,revision='one',fingerprint=test['fingerprint'],section='Drop',offers=offers))
  assert self.path=='/api/rack/build' and not body['load'] and body['slots'][0]['family']=='live:eq eight'
  built.append(body['name'])
  folder=engine._app.browser.user_library
  for _ in range(4):folder=folder.children[0]
  folder.children.append(Obj(name=built[-1]+'.adg',is_loadable=True,is_folder=False,children=[]))
  self.emit(dict(ok=True))
 def log_message(self,*a):pass
with tempfile.TemporaryDirectory() as td, http.server.ThreadingHTTPServer(('127.0.0.1',0),Handler) as server:
 threading.Thread(target=server.serve_forever,daemon=True).start()
 f=str(pathlib.Path(td)/'info.json'); bridge=Bridge(engine.handle,lambda *a:None,f)
 env=dict(os.environ,PLUGSHELF_URL='http://127.0.0.1:'+str(server.server_port),GROOVEPILOT_INFO=f,GROOVEPILOT_ASSISTANT='/dev/null',GROOVEPILOT_LANG='de')
 process=subprocess.Popen(['app/.build/release/GroovePilot','-provider','Off','--ask','--yes','Mixracks','Lade Mixracks'],env=env,stdout=subprocess.PIPE,text=True)
 end=time.time()+40
 while process.poll() is None and time.time()<end:song.tick();bridge.poll();time.sleep(.01)
 print(process.communicate(timeout=1)[0])
 assert len(built)==2
 for t in engine.state()['tracks']:
  seen=[x for x in t['devices'] if x.startswith('GP Mix ')]
  if t['name'] in ['Kick','Hi-Hats']:assert len(seen)==1 and seen[0].startswith('GP Mix '+t['id']+' ')
  else:assert not seen
