import React from 'react';
import {Audio} from '@remotion/media';
import {AbsoluteFill, CanvasImage, Composition, Easing, interpolate, registerRoot, Sequence, staticFile, Track, useCurrentFrame} from 'remotion';

const yellow = '#ffce47';
const ink = '#16191c';
const paper = '#f2f0e7';
const mint = '#b7e6d2';
const sans = '"Helvetica Neue", Arial, sans-serif';
const mono = 'Menlo, monospace';
const pos = (left: number, top: number): React.CSSProperties => ({position: 'absolute', left, top});
const ease = {extrapolateLeft:'clamp', extrapolateRight:'clamp', easing:Easing.bezier(.24,.78,.27,1)} as const;
const mix = (f:number, a:number, b:number, x:number, y:number) => interpolate(f,[a,b],[x,y],ease);
const label:React.CSSProperties = {fontFamily:mono, fontSize:29, letterSpacing:-1};
const title:React.CSSProperties = {fontWeight:750, fontSize:106, letterSpacing:-6, lineHeight:1.04};

function Picture({file,width,style}: {file:string; width:number; style?:React.CSSProperties}) {
  return <CanvasImage src={staticFile('ui/'+file+'.png')} style={{width, ...style}}/>;
}

// Poses are specified against the 840-point native screenshot, with the camera anchored on the action.
function Panel({file, x,y,zoom}: {file:string; x:number;y:number;zoom:number}) {
  return <Picture file={file} width={840*zoom} style={pos(x,y)}/>;
}
function Pointer({x,y,pressed=false}: {x:number;y:number;pressed?:boolean}) {
  return <svg width="52" height="65" viewBox="0 0 32 40" style={{...pos(x,y),scale:pressed?.82:1, transformOrigin:'0 0'}}>
    <path d="M2 2L28 20L17 22L12 37Z" fill={yellow} stroke={ink} strokeWidth="2.6" strokeLinejoin="round"/>
  </svg>;
}
function Wordmark({size}: {size:number}) {
  return <span style={{fontFamily:sans,fontSize:size,fontWeight:850,letterSpacing:-size*.078,lineHeight:.98}}>Roost</span>;
}
function Intro() {
  const f=useCurrentFrame();
  const cut=mix(f,41,60,0,1);
  return <AbsoluteFill style={{background:yellow,color:ink, overflow:'hidden'}}>
    <div style={{...pos(75,69),...label}}>macOS</div>
    <div style={{...pos(70,327),width:940,display:'flex',justifyContent:'center',scale:mix(f,0,21,.84,1)}}><Wordmark size={333}/></div>
    <div style={{...pos(88,700),fontSize:58,letterSpacing:-2.5,fontWeight:600,opacity:mix(f,4,16,0,1)}}>Ngay trên notch của MacBook.</div>
    <div style={{position:'absolute',left:'50%',top:-2,translate:'-50% 0',width:mix(cut,0,1,208,1130),height:mix(cut,0,1,54,1375),
      borderRadius:'0 0 40px 40px',background:ink}}/>
  </AbsoluteFill>;
}
function Approval() {
  const f=useCurrentFrame();
  const zoom=mix(f,35,65,1.48,2.16);
  const x=mix(f,35,65,540-420*1.48,675-667*2.16);
  const y=mix(f,35,65,264,163);
  const click=mix(f,69,83,0,1);
  const exit=mix(f,82,99,0,1);
  const px=x+667*zoom, py=y+167*zoom;
  return <AbsoluteFill style={{background:paper,color:ink,overflow:'hidden'}}>
    <div style={{...pos(74,64),...label}}>Claude Code</div>
    <div style={{position:'absolute',inset:'260px 0 0',background:'linear-gradient(150deg,#274d50,#5f9087 66%,#afc4a6)',borderTop:'9px solid '+ink}}/>
    <div style={{...pos(439,263),width:202,height:40,borderRadius:'0 0 17px 17px',background:ink,opacity:exit}}/>
    <div style={{position:'absolute',inset:0,translate:'0 '+(-460*exit)+'px',opacity:1-exit}}>
      <Panel file="standard-perm" x={x} y={y} zoom={zoom}/>
      <div style={{...pos(px-56,py-34),width:112,height:68,border:'4px solid '+yellow,borderRadius:40,scale:1+click*.5,opacity:mix(f,62,69,0,1)*(1-click)}}/>
    </div>
    {f<87 && <Pointer x={mix(f,20,69,874,px+4)} y={mix(f,20,69,890,py+3)} pressed={f>=69 && f<76}/>}
    <div style={{...pos(68,840),...title,color:'white',opacity:1-exit}}>Claude xin phép.<br/>Duyệt ngay ở đây.</div>
    <div style={{...pos(68,853),...title,color:yellow,opacity:exit,translate:'0 '+(1-exit)*60+'px'}}>Lệnh chạy tiếp.</div>
    <div style={{...pos(72,1170),font:'31px '+mono,color:'#fff'}}>{f<83?'$ npm run build && npm test':'▸ Building…'}</div>
  </AbsoluteFill>;
}
function Build() {
  const f=useCurrentFrame();
  const done=f>=41;
  return <AbsoluteFill style={{background:ink,color:paper,overflow:'hidden'}}>
    <div style={{...pos(69,72),...label,color:mint}}>Roost Live Activity</div>
    <div style={{...pos(63,197),...title,fontSize:111}}>Theo dõi build<br/><span style={{color:mint}}>ngay trên notch.</span></div>
    <div style={{position:'absolute',left:53,right:53,top:560,height:274,borderRadius:36,background:'#364944',overflow:'hidden'}}>
      <Panel file={done?'live-tests':'live-building'} x={489-420*2.13} y={-58} zoom={2.13}/>
    </div>
    <Picture file={done?'pet-done':'pet-thinking'} width={412} style={{...pos(611,915),rotate:mix(f,41,54,-4,0)+'deg', scale:done?mix(f,41,54,.91,1):1}}/>
    <div style={{...pos(70,991),font:'46px '+mono,color:mint}}>{done?'✓ Tests passed':'▸ Building…'}</div>
  </AbsoluteFill>;
}
function Files() {
  const f=useCurrentFrame();
  const k=mix(f,21,55,0,1);
  const zoom=1.47;
  const x=540-zoom*420, y=224;
  const fileX=mix(k,0,1,230,x+zoom*655), fileY=mix(k,0,1,760,y+zoom*107);
  return <AbsoluteFill style={{background:'#dac4ff',color:ink,overflow:'hidden'}}>
    <div style={{...pos(70,66),...label}}>Khay file</div>
    <Panel file="standard-tray" x={x} y={y} zoom={zoom}/>
    {f<58 && <div style={{...pos(x+245*zoom,y+73*zoom),width:80*zoom,height:91*zoom,background:'#000'}}/>}
    <div style={{...pos(fileX-88,fileY-106),width:176,height:212,borderRadius:14,background:'#f65c55',color:'#fff',display:'grid',placeItems:'center',
      font:'bold 48px '+sans,rotate:mix(k,0,1,-12,3)+'deg',scale:mix(k,0,1,1.2,.30),opacity:1-mix(f,53,60,0,1),boxShadow:'0 15px 26px #35253822'}}>PDF</div>
    <Pointer x={fileX+10} y={fileY+24}/>
    <div style={{...pos(66,990),...title}}>Kéo lên.<br/>Cất tạm <span style={{fontStyle:'italic'}}>ở đây.</span></div>
  </AbsoluteFill>;
}
function Music() {
  const f=useCurrentFrame();
  const swap=f>=53;
  const flip=swap ? mix(f,53,63,-83,0) : mix(f,46,53,0,83);
  return <AbsoluteFill style={{background:swap?'#292522':yellow,color:swap?paper:ink,overflow:'hidden'}}>
    <div style={{...pos(68,68),...label}}>Roost Radio</div>
    <div style={{...pos(58,201),...title,fontSize:125}}>{swap?'Đổi cả':'Đổi bài.'}<br/>{swap?'giao diện.':'Xem lịch.'}</div>
    <div style={{...pos(-155,673),width:1390,height:1390,borderRadius:'50%',background:swap?'#4f433a':'#2c2b2b',
      border:'32px solid '+(swap?'#55483d':'#383637'), rotate:f*1.4+'deg'}}>
      <div style={{...pos(50,50),inset:50,borderRadius:'50%',border:'3px dashed #a18a6a'}}/>
      <div style={{...pos(290,165),width:20,height:20,borderRadius:'50%',background:yellow}}/>
    </div>
    <div style={{position:'absolute',inset:0,transformOrigin:'50% 61%',transform:'perspective(1650px) rotateX('+flip+'deg)'}}>
      <Panel file={swap?'cassette-media':'standard-media'} x={540-420*1.49} y={637} zoom={1.49}/>
    </div>
  </AbsoluteFill>;
}
function Outro() {
  const f=useCurrentFrame();
  return <AbsoluteFill style={{alignItems:'center',justifyContent:'center',background:yellow,color:ink}}>
    <CanvasImage src={staticFile('icon.png')} style={{width:180,height:180,borderRadius:38,marginBottom:48,scale:mix(f,0,14,.76,1)}}/>
    <Wordmark size={266}/>
    <div style={{marginTop:48,font:'500 46px '+sans}}>Dành cho macOS</div>
    <div style={{position:'absolute',bottom:115,font:'bold 44px '+mono}}>getroost.site</div>
  </AbsoluteFill>;
}
function Film() {
  return <AbsoluteFill style={{background:ink,fontFamily:sans}}>
    <Audio src={staticFile('threads-cut-score.m4a')}/>
    <Track name="Phim">
      <Sequence name="Roost" from={0} durationInFrames={60}><Intro/></Sequence>
      <Sequence name="Duyệt lệnh" from={60} durationInFrames={112}><Approval/></Sequence>
      <Sequence name="Live Activity" from={172} durationInFrames={83}><Build/></Sequence>
      <Sequence name="Khay file" from={255} durationInFrames={100}><Files/></Sequence>
      <Sequence name="Nhạc và giao diện" from={355} durationInFrames={115}><Music/></Sequence>
      <Sequence name="Tải Roost" from={470} durationInFrames={70}><Outro/></Sequence>
    </Track>
  </AbsoluteFill>;
}
registerRoot(()=><Composition id="ThreadsCut" width={1080} height={1350} fps={30} durationInFrames={540} component={Film}/>);
