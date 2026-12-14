import React from 'react';
import {AbsoluteFill, Composition, Easing, Img, OffthreadVideo, Sequence, staticFile, useCurrentFrame, useVideoConfig} from 'remotion';
import {Audio} from '@remotion/media';

const ink='#282b2a', cream='#f8f5ee', copper='#a54223';
const font='"Helvetica Neue",Arial,sans-serif', display='Georgia,serif';
const file=(name:string)=>staticFile('recorded/'+name);
const step=(f:number,a:number,b:number)=>Math.max(0,Math.min(1,(f-a)/(b-a)));
const smooth=Easing.bezier(.45,0,.24,1);
const ease=(f:number,a:number,b:number)=>smooth(step(f,a,b));
const mix=(a:number,b:number,t:number)=>a+(b-a)*t;
const rad=(v:number)=>v*Math.PI/180;
const pos=(left:number,top:number):React.CSSProperties=>({position:'absolute',left,top});
const space3d:React.CSSProperties={position:'absolute',transformStyle:'preserve-3d',transformOrigin:'0 0'};
const lens=2300;
type View={frame:number; yaw:number; pitch:number; roll:number; lid:number; size:number; x:number; y:number; u:number; v:number};
// (u,v) is the on-screen subject in the model's coordinates relative to the hinge.
// Keep it under (x,y) as both camera angle and distance change.
function keyframes(vertical:boolean,w:number,h:number):View[] {
  const hero=(frame:number,yaw:number,pitch:number,roll:number,lid:number,size:number,x:number,y:number,v:number):View =>
    ({frame,yaw,pitch,roll,lid,size,x:w*(vertical?x:x-.02),y:h*(vertical?y:y-.038),u:0,v});
  const close=(frame:number,yaw:number,pitch:number,roll:number,size:number,u:number,v:number,y:number):View =>
    ({frame,yaw,pitch,roll,lid:9,size,x:w*.50,y:h*(vertical?y:y+.104),u,v});
  const wide=vertical?.69:.78, near=vertical?1.22:1.56;
  return [
    hero(0,-48,-16,-7,-64,wide*.94,vertical?.56:.72,vertical?.68:.65,-160),
    hero(33,-28,-14,-4,2,wide,vertical?.56:.70,vertical?.64:.61,-170),
    hero(61,-18,-12,-3,9,wide*1.02,vertical?.55:.68,vertical?.64:.61,-173),
    close(89,-8,-4,-1,near,0,-575,.53),
    close(111,-7,-4,-1,near*1.04,6,-575,.53),
    close(138,7,-4,1,near*1.77,222,-515,.55),
    close(176,6,-4,1,near*1.8,227,-515,.55),
    close(198,11,-7,1.5,near*1.08,15,-540,.54),
    close(243,9,-5,1,near*1.08,15,-540,.54),
    close(274,-4,-3,-.6,near*1.42,73,-468,.56),
    close(306,-3,-3,-.5,near*1.41,73,-473,.56),
    close(330,-10,-6,-1,near*1.34,0,-608,.50),
    close(414,6,-4,1,near*1.36,0,-608,.51),
    close(432,1,-3,0,near*1.18,0,-552,.52),
    close(516,-6,-3,-1,near*1.2,5,-555,.52),
    hero(561,25,-13,3,9,wide,vertical?.51:.68,vertical?.62:.61,-165),
    hero(615,32,-15,4,6,wide*.89,vertical?.51:.69,vertical?.62:.62,-165),
    hero(659,37,-15,3,-7,wide*.86,vertical?.51:.69,vertical?.63:.62,-165),
  ];
}
function camera(f:number,keys:View[]) {
  const end=keys.findIndex(key=>key.frame>=f);
  if(end<=0)return end===0?keys[0]:keys[keys.length-1];
  const a=keys[end-1], b=keys[end], t=ease(f,a.frame,b.frame);
  const view={...a};
  for(const k of Object.keys(view) as (keyof View)[])view[k]=mix(a[k],b[k],t);
  return view;
}
function projection(c:View) {
  const l=rad(c.lid), y=rad(c.yaw), p=rad(c.pitch), r=rad(c.roll);
  const ly=c.v*Math.cos(l), lz=c.v*Math.sin(l);
  const xx=c.u*Math.cos(y)+lz*Math.sin(y), zz=-c.u*Math.sin(y)+lz*Math.cos(y);
  const yy=ly*Math.cos(p)-zz*Math.sin(p), z=ly*Math.sin(p)+zz*Math.cos(p);
  const k=lens/(lens-z);
  return {x:(xx*Math.cos(r)-yy*Math.sin(r))*k,y:(xx*Math.sin(r)+yy*Math.cos(r))*k};
}
function MetalPlate({w,h,depth,r,fill,children}:{w:number;h:number;depth:number;r:number;fill:string;children?:React.ReactNode}) {
  // Parallel rounded profiles form the chamfer and the continuous metal edge, including at grazing camera angles.
  return <div style={{...space3d,width:w,height:h}}>
    {Array.from({length:depth},(_,i)=><div key={i} style={{position:'absolute',inset:0,borderRadius:r,background:i===0?'#555a5b':i<3?'#7d8384':i===depth-1?'#dce0de':'#a0a6a6', transform:'translateZ('+(-depth+i)+'px)'}}/>)}
    <div style={{position:'absolute',inset:0,borderRadius:r,background:fill,overflow:'hidden',transform:'translateZ(.4px)'}}>{children}</div>
  </div>;
}
function IdleDisplay({end=false}:{end?:boolean}) {
  return <AbsoluteFill style={{background:'radial-gradient(ellipse at 77% 2%,#f8bd81,transparent 46%),radial-gradient(ellipse at 2% 85%,#367f77,transparent 56%),linear-gradient(130deg,#183c48,#72978a 42%,#cf906a 75%,#724c55)'}}>
    <div style={{position:'absolute',left:-124,top:272,width:1360,height:850,borderRadius:'49%',transform:'rotate(-22deg)',background:'linear-gradient(168deg,#fff5cf6b,#edc09f14 12%,#264e5305 35%)',borderTop:'2px solid #faf0c648'}}/>
    <div style={{position:'absolute',top:0,left:'50%',translate:'-50% 0',width:150,height:24,borderRadius:'0 0 10px 10px',background:'#111314'}}/>
    {end&&<div style={{position:'absolute',left:0,right:0,top:170,textAlign:'center',color:'#fff9e9',font:'italic 104px '+display,letterSpacing:-5}}>Roost</div>}
    <OffthreadVideo src={file(end?'cheer.mov':'wave.mov')} muted transparent playbackRate={end?.69:.85}
      style={{position:'absolute',bottom:10,right:17,width:end?338:252}}/>
  </AbsoluteFill>;
}
function Screen() {
  const plate=(name:string,rate:number)=><OffthreadVideo src={file('screen-'+name+'.mp4')} muted playbackRate={rate} style={{width:'100%',height:'100%',objectFit:'fill'}}/>;
  return <>
    <Sequence durationInFrames={75}><IdleDisplay/></Sequence>
    <Sequence from={75} durationInFrames={120}>{plate('allow',.68)}</Sequence>
    <Sequence from={195} durationInFrames={120}>{plate('reply',1.16)}</Sequence>
    <Sequence from={315} durationInFrames={53}>{plate('building',1)}</Sequence>
    <Sequence from={368} durationInFrames={52}>{plate('passed',1)}</Sequence>
    <Sequence from={420} durationInFrames={48}>{plate('usage',.88)}</Sequence>
    <Sequence from={468} durationInFrames={60}>{plate('tray',.8)}</Sequence>
    <Sequence from={528} durationInFrames={132}><IdleDisplay end/></Sequence>
  </>;
}
function Laptop({c}:{c:View}) {
  const focus=projection(c);
  return <div style={{...pos(c.x-c.size*focus.x,c.y-c.size*focus.y),width:0,height:0,transform:'scale('+c.size+')',transformOrigin:'0 0'}}>
    <div style={{...space3d,width:0,height:0,perspective:lens,perspectiveOrigin:'0 0'}}>
      <div style={{...space3d,transform:'rotateZ('+c.roll+'deg) rotateX('+c.pitch+'deg) rotateY('+c.yaw+'deg)'}}>
        <div style={{...space3d, transform:'rotateX(90deg) translateX(-520px)'}}>
          <MetalPlate w={1040} h={632} depth={15} r={24} fill="#abb2b3">
            <Img src={file('keyboard.svg')} style={{width:'100%',height:'100%'}}/>
            <div style={{position:'absolute',inset:0,background:'linear-gradient('+(110+c.yaw)+'deg,#ffffff32,transparent 42%,#313d461e)'}}/>
          </MetalPlate>
        </div>
        <div style={{...space3d,transform:'rotateX('+c.lid+'deg) translate(-518px,-658px)'}}>
          <MetalPlate w={1036} h={658} depth={8} r={26} fill="linear-gradient(118deg,#d3d9d8,#626c6c 32%,#d3d9d7 73%,#7a8382)">
            <div style={{position:'absolute',inset:3,borderRadius:23,background:'#151817',border:'2px solid #272d2a'}}/>
            <div style={{...pos(13,12),width:1010,height:632,overflow:'hidden',borderRadius:'16px 16px 5px 5px',background:'#233e3d'}}><Screen/></div>
            <div style={{position:'absolute',inset:4,borderRadius:22,background:'linear-gradient('+(110+c.yaw*.8)+'deg,#ffffff0b 0%,transparent 52%,#d8e1dd08 78%,transparent)',pointerEvents:'none'}}/>
          </MetalPlate>
        </div>
        <div style={{...pos(-356,-3),width:712,height:7,borderRadius:3,background:'linear-gradient(#565b5b,#171c1b,#535858)',transform:'translateZ(3px)'}}/>
      </div>
    </div>
  </div>;
}
type Line={a:number;b:number;title:string;accent:string};
const words:Line[]=[
  {a:75,b:195,title:'Claude xin phép.',accent:'Bạn duyệt.'},
  {a:195,b:315,title:'Một câu hỏi.',accent:'Một cú bấm.'},
  {a:315,b:420,title:'Theo dõi build',accent:'trên notch.'},
  {a:420,b:468,title:'Hạn mức AI',accent:'trong tầm mắt.'},
  {a:468,b:528,title:'Kéo một tệp.',accent:'Cất vào khay.'}
];
function Titles({f,w,h,vertical}:{f:number;w:number;h:number;vertical:boolean}) {
  const hero=f<75, end=f>=528, chapter=words.find(s=>f>=s.a&&f<s.b);
  const logoReveal=end?ease(f,535,563):1;
  if(hero||end) {
    const visible=hero?1-ease(f,55,75):logoReveal;
    return <AbsoluteFill style={{color:ink,opacity:visible}}>
      <div style={{...pos(w*.061,h*(vertical?.095:.26)),font:'700 '+(vertical?154:158)+'px/.97 '+font,letterSpacing:-12,translate:'0 '+(1-visible)*16+'px'}}>Roost<span style={{color:copper}}>.</span></div>
      <div style={{...pos(w*.065,h*(vertical?.24:.49)),font:'italic '+(vertical?48:49)+'px/1.12 '+display,letterSpacing:-2,color:copper}}>{end?'Dành cho macOS.':'Ngay trên notch.'}</div>
      {end&&<div style={{...pos(w*.068,h*(vertical?.86:.73)),font:'600 '+(vertical?38:37)+'px '+font,letterSpacing:-1.2}}>getroost.site</div>}
    </AbsoluteFill>;
  }
  if(!chapter)return null;
  const k=ease(f,chapter.a,chapter.a+10),out=1-ease(f,chapter.b-7,chapter.b);
  return <div style={{...pos(w*.060,h*(vertical?.064:.049)),opacity:k*out,translate:'0 '+(1-k)*15+'px',color:ink,font:'650 '+(vertical?78:61)+'px/1.06 '+font,letterSpacing:vertical?-4:-2.7}}>
    {chapter.title}{vertical?<br/>:' '}<span style={{fontFamily:display,fontStyle:'italic',fontWeight:400,color:copper}}>{chapter.accent}</span>
  </div>;
}
function StudioFilm(){
  const f=useCurrentFrame(),{width,height}=useVideoConfig(),vertical=height>width;
  const w=vertical?1080:1600, h=vertical?1350:900, c=camera(f,keyframes(vertical,w,h));
  const shadow=1-ease(f,55,94)+ease(f,522,565);
  return <AbsoluteFill style={{overflow:'hidden',background:cream}}>
    <Audio src={file('roost-score.m4a')}/>
    <div style={{position:'absolute',width:w,height:h,transform:'scale('+width/w+')',transformOrigin:'0 0',overflow:'hidden',
      background:'radial-gradient(ellipse at 78% 13%,#fffdf7 0%,transparent 56%),linear-gradient(164deg,#f4f1e8 10%,#e1e4d9 62%,#c9d0c1 100%)'}}>
      <div style={{...pos(w*(vertical?.12:.38),h*(vertical?.83:.86)),width:w*.57,height:h*.05,borderRadius:'50%',background:'#34463b',filter:'blur(23px)',opacity:shadow*.26,transform:'rotate(-2deg)'}}/>
      <Laptop c={c}/>
      <Titles f={f} w={w} h={h} vertical={vertical}/>
    </div>
  </AbsoluteFill>;
}
export const StudioFilmCompositions=()=> <>
  <Composition id="RoostStudioWide" component={StudioFilm} fps={30} durationInFrames={660} width={1920} height={1080}/>
  <Composition id="RoostStudioFeed" component={StudioFilm} fps={30} durationInFrames={660} width={1080} height={1350}/>
</>;
