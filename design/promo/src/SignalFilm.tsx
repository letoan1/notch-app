import React from 'react';
import {AbsoluteFill, Audio, Composition, Img, Sequence, registerRoot, staticFile, useCurrentFrame, useVideoConfig} from 'remotion';

const ink = '#201d2c';
const family = '"Helvetica Neue", Helvetica, Arial, sans-serif';
const clamp = (n: number) => Math.min(1, Math.max(0, n));
const ease = (frame: number, a: number, b: number) => {
  const t = clamp((frame-a)/(b-a));
  return t*t*(3-2*t);
};
const join = (a: number,b: number,t: number) => a+(b-a)*t;
const file = (name: string) => staticFile('motion/'+name);
const sequenceFile = (folder: string, frame: number, ext='png') => file(folder+'/'+String(Math.round(frame)).padStart(3,'0')+'.'+ext);
const pos = (x: number,y: number): React.CSSProperties => ({position:'absolute',left:x,top:y});
const textStyle: React.CSSProperties = {fontFamily:family,fontWeight:700,letterSpacing:'-.071em',lineHeight:1.11,whiteSpace:'nowrap'};
const light = 'radial-gradient(ellipse at 74% 24%, #ffffff 2%, #f6f3fa 61%, #e2deec 100%)';

function Mark({x,y,size,frame,roll=0}:{x:number;y:number;size:number;frame:number;roll?:number}) {
  return <Img src={sequenceFile('emblem',Math.min(144,Math.max(1,frame)))} style={{...pos(x-size/2,y-size*7/18),width:size,transform:'rotate('+roll+'deg)'}}/>;
}

function Identity({end=false}:{end?:boolean}) {
  const f=useCurrentFrame(), {width:w,height:h}=useVideoConfig(), tall=w<h;
  const approach=end?ease(f,0,19):ease(f,3,38);
  const width=tall?w*.82:w*.36;
  const cx=tall?w*.5:w*.31, cy=tall?h*.38:h*.48;
  const fly=end?0:ease(f,51,60);
  const size=join(end?width*.67:w*1.44,width,approach)*(1+fly*.48);
  const x=join(w*.5,cx,approach)-fly*w*.22;
  const y=join(h*.46,cy,approach)-fly*h*.09;
  const typeX=tall?0:w*.49, typeW=tall?w:w*.48, typeY=tall?h*.57:h*.35;
  return <AbsoluteFill style={{background:light,color:ink,overflow:'hidden'}}>
    <div style={{...pos(cx-width*.35,cy+width*.31),width:width*.72,height:width*.067,borderRadius:'50%',background:'#322343',filter:'blur(24px)',opacity:approach*.2}}/>
    <Mark x={x} y={y} size={size} frame={end?82+f*.65:1+f*1.18} roll={join(-17,-7,approach)-fly*14}/>
    <div style={{...pos(typeX,typeY),width:typeW,textAlign:tall?'center':'left',transform:'translateY('+(-fly*120)+'px)',opacity:1-fly}}>
      <div style={{...textStyle,fontSize:tall?w*.235:w*.149,lineHeight:1.02}}>
        {'Roost'.split('').map((c,i)=>{
          const a=ease(f,(end?3:12)+i*1.4,(end?16:27)+i*1.4);
          return <span key={i} style={{display:'inline-block',opacity:a,transform:'translateY('+(1-a)*65+'px) rotate('+(1-a)*9+'deg)'}}>{c}</span>;
        })}
      </div>
      <div style={{fontFamily:family,fontSize:w*(tall?.044:.026),fontWeight:500,letterSpacing:'-.047em',color:'#595064',marginTop:12,opacity:ease(f,end?14:27,end?25:39)}}>{end?'getroost.site':'Dành cho macOS'}</div>
    </div>
  </AbsoluteFill>;
}

// The desktop curves are drawn specifically for this film. The app panel sits on its top edge.
function Wallpaper() {
  return <svg width="100%" height="100%" viewBox="0 0 1800 920" preserveAspectRatio="none" style={{display:'block'}}>
    <defs>
      <linearGradient id="sky" x2=".91" y2="1" gradientUnits="objectBoundingBox"><stop stopColor="#baa8ec"/><stop offset=".52" stopColor="#7361a4"/><stop offset="1" stopColor="#322853"/></linearGradient>
      <linearGradient id="ribbon" x1="0" x2=".45" y1="0" y2="1"><stop stopColor="#edcbe2"/><stop offset=".19" stopColor="#a998d6"/><stop offset=".73" stopColor="#62518e"/><stop offset="1" stopColor="#312747"/></linearGradient>
      <linearGradient id="pearl" x1="0" x2=".7" y2="1"><stop stopColor="#574e85"/><stop offset=".44" stopColor="#d0badd"/><stop offset=".54" stopColor="#ffe5df"/><stop offset=".68" stopColor="#d097b3"/><stop offset="1" stopColor="#77649b"/></linearGradient>
    </defs>
    <rect width="1800" height="920" fill="url(#sky)"/>
    <path d="M-180 550C220 690 535 520 875 175S1470-255 1910-120L1910 920H-180Z" fill="url(#ribbon)"/>
    <path d="M-140 990C460 950 660 865 1010 452S1510 10 1920 160L1920 970Z" fill="url(#pearl)"/>
    <path d="M1000 920C1280 720 1350 260 1870 218L1890 940Z" fill="url(#ribbon)"/>
  </svg>;
}

function Approval() {
  const f=useCurrentFrame(),{width:w,height:h}=useVideoConfig(),tall=w<h;
  const intro=ease(f,0,23), focus=ease(f,48,77);
  const retreat=ease(f,103,120);
  const normal=tall?.83:1;
  const mag=normal*join(1,1.54,focus)*(1+retreat*.12);
  const px=w*.5-(tall?405:380)*focus;
  const edgeY=(tall?h*.45:h*.47)-(tall?65:105)*focus;
  // The anchor rests near the right-hand button when the recorded cursor clicks.
  const tilt=join(-14,-4,intro)+4*focus;
  const raw=Math.min(83,Math.max(1,Math.floor((f-28)*.99)+1));
  return <AbsoluteFill style={{background:light,perspective:2000,overflow:'hidden'}}>
    <div style={{...pos(px,edgeY+(1-intro)*135),transformStyle:'preserve-3d',transform:'scale('+mag+') rotateZ('+tilt+'deg) rotateY('+join(-20,-2,focus)+'deg) rotateX('+join(10,1,focus)+'deg)'}}>
      <div style={{...pos(-770,-(tall?346:247)),width:1540,textAlign:'center',color:ink,...textStyle,fontSize:tall?115:117,opacity:(1-ease(f,52,70))}}>
        {tall?<>Claude cần<br/><i style={{color:'#79619f'}}>bạn duyệt.</i></>:<>Claude cần <i style={{color:'#79619f'}}>bạn duyệt.</i></>}
      </div>
      <div style={{...pos(-1060,-8),width:2120,height:1040,padding:'10px 10px 12px',boxSizing:'border-box',borderRadius:49,background:'linear-gradient(171deg,#fbfafb,#45404a 3%,#18151c 12%,#08090b 97%,#b4abc1)',boxShadow:'0 -2px 1px #fff, 0 3px 4px #40384870, 0 25px 60px #31214640'}}>
        <div style={{border:'9px solid #17151a',borderTopWidth:8,borderRadius:40,overflow:'hidden',height:'100%',boxSizing:'border-box'}}><Wallpaper/></div>
      </div>
      <div style={{...pos(-571,5),width:1142,height:366,transformOrigin:'50% 0%',transform:'scale('+join(.28,1,ease(f,0,23))+','+join(.13,1,ease(f,0,26))+')',borderRadius:'0 0 31px 31px',overflow:'hidden',background:'#000',boxShadow:'0 8px 15px #231a3835'}}>
        <Img src={sequenceFile('allow',raw,'jpg')} style={{width:'100%',display:'block',opacity:ease(f,9,23)}}/>
      </div>
      <div style={{...pos(302,87),width:238,height:133,borderRadius:72,overflow:'hidden',background:'#09090b',border:'3px solid #e9e3f2',boxShadow:'0 12px 23px #100b1990, 0 1px 0 2px #585261',transform:'rotate(-3deg) scale('+join(.73,1,ease(f,52,68))+')',opacity:ease(f,52,68)*(1-ease(f,101,114))}}>
        <Img src={sequenceFile('allow',raw,'jpg')} style={{...pos(119-1080*1.81,66-330*1.81),width:1180*1.81,maxWidth:'none'}}/>
      </div>
    </div>
    <div style={{...pos(w*(tall?.11:.12),h*.14),...textStyle,fontSize:w*(tall?.094:.065),color:ink,opacity:ease(f,71,83)*(1-retreat),transform:'translateY('+((1-ease(f,71,83))*22)+'px)'}}>Một cú <i style={{color:'#78609a'}}>click.</i></div>
  </AbsoluteFill>;
}

function Live() {
  const f=useCurrentFrame(),{width:w,height:h}=useVideoConfig(),tall=w<h;
  const enter=ease(f,0,20),change=ease(f,47,60),out=ease(f,96,108);
  const s=tall?w*.88:w*.60, left=(w-s)/2, top=tall?h*.52:h*.50;
  return <AbsoluteFill style={{background:'radial-gradient(ellipse at 70% 82%,#493e67,#211d30 50%,#15131d)',color:'#f9f6ff',overflow:'hidden'}}>
    <div style={{...pos(0,tall?h*.17:h*.11),width:w,textAlign:'center',...textStyle,fontSize:tall?w*.112:w*.073,transform:'translateY('+((1-enter)*40-out*40)+'px)',opacity:enter*(1-out)}}>
      {tall?<>Theo dõi<br/><i style={{color:'#b9b0f8'}}>bản build.</i></>:<>Theo dõi <i style={{color:'#b9b0f8'}}>bản build.</i></>}
    </div>
    <div style={{...pos(left,top),width:s,height:s*.274,perspective:1350}}>
      <div style={{position:'relative',height:'100%',transform:'translateY('+((1-enter)*115)+'px) rotateX('+join(41,0,enter)+'deg) rotateZ('+join(-8,0,enter)+'deg) scale('+join(.94,1.03,change)+')',borderRadius:s*.049,background:'#000',boxShadow:'0 1px 2px #eeebff90 inset, 0 -2px 1px #b5a1dd91, 0 19px 34px #09060d70',overflow:'hidden'}}>
        <Img src={file('build.png')} style={{width:'100%',position:'absolute'}}/>
        <Img src={file('pass.png')} style={{width:'100%',position:'absolute',opacity:change}}/>
      </div>
    </div>
    <div style={{position:'absolute',height:3,width:w*.68,left:w*.16,top:top+s*.33,background:'linear-gradient(90deg,transparent,#9b86d47a,transparent)',opacity:enter*(1-out)}}/>
  </AbsoluteFill>;
}

function Celebration(){
  const f=useCurrentFrame(), {width:w,height:h}=useVideoConfig(),tall=w<h;
  const a=ease(f,0,14),size=tall?w*.77:w*.32, cx=tall?w*.5:w*.69,cy=tall?h*.62:h*.51;
  return <AbsoluteFill style={{background:'radial-gradient(ellipse at 63% 40%,#f2e5ed,#d9c6d4 72%,#c2adbe)',overflow:'hidden',color:'#312128'}}>
    <div style={{...pos(tall?0:w*.092,tall?h*.19:h*.31),width:tall?w:w*.42,textAlign:tall?'center':'left',...textStyle,fontSize:tall?w*.14:w*.087,opacity:a,transform:'translateY('+((1-a)*36)+'px)'}}>
      Test xanh<span style={{color:'#b56b4e'}}>.</span><br/><i style={{color:'#81445d'}}>Mèo vui.</i>
    </div>
    <div style={{...pos(cx-size*.33,cy+size*.34),width:size*.7,height:size*.06,borderRadius:'50%',background:'#70503a',filter:'blur(17px)',opacity:.22*a}}/>
    <Img src={sequenceFile('cheer',Math.min(63,1+f*.72))} style={{...pos(cx-size/2,cy-size*.415+(tall?h*.03:0)),width:size,transform:'translateY('+((1-a)*75)+'px) scale('+join(.80,1,a)+') rotate('+join(-8,0,a)+'deg)',filter:'drop-shadow(0 10px 5px #714e4129)'}}/>
  </AbsoluteFill>;
}

function SignalFilm(){
  return <AbsoluteFill style={{background:'#f7f4f9'}}>
    <Sequence durationInFrames={60}><Identity/></Sequence>
    <Sequence from={60} durationInFrames={120}><Approval/></Sequence>
    <Sequence from={180} durationInFrames={108}><Live/></Sequence>
    <Sequence from={288} durationInFrames={69}><Celebration/></Sequence>
    <Sequence from={357} durationInFrames={75}><Identity end/></Sequence>
    <Audio src={file('signal.m4a')}/>
  </AbsoluteFill>;
}
function Films(){
  return <><Composition id="SignalWide" component={SignalFilm} durationInFrames={432} fps={30} width={1600} height={900}/>
    <Composition id="SignalFeed" component={SignalFilm} durationInFrames={432} fps={30} width={1080} height={1350}/></>;
}
registerRoot(Films);
