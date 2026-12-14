import React from 'react';
import {AbsoluteFill, Audio, Composition, Easing, interpolate, OffthreadVideo, Sequence, staticFile, Track, useCurrentFrame} from 'remotion';

const cream = '#f6f1df';
const black = '#19291f';
const lime = '#d9f777';
const red = '#af482c';
const sans = '"Helvetica Neue", Arial, sans-serif';
const serif = 'Georgia, serif';
const mono = 'Menlo, monospace';
const file = (name: string) => staticFile('recorded/' + name);
const ease = {extrapolateLeft:'clamp',extrapolateRight:'clamp',easing:Easing.bezier(.22,.78,.24,1)} as const;
const anim = (f:number,a:number,b:number,x:number,y:number) => interpolate(f,[a,b],[x,y],ease);
const at = (left:number,top:number): React.CSSProperties => ({position:'absolute',left,top});

function Header({section,dark=false}:{section:string;dark?:boolean}) {
  return <div style={{...at(65,57), width:950, display:'flex', alignItems:'baseline',justifyContent:'space-between', color:dark?cream:black}}>
    <span style={{fontFamily:sans,fontSize:48,fontWeight:800,letterSpacing:-3.4}}>Roost</span>
    <span style={{fontFamily:mono,fontSize:24,letterSpacing:-.9}}>{section}</span>
  </div>;
}
function Pet({name,size,left,top,rate=1}:{name:string;size:number;left:number;top:number;rate?:number}) {
  return <OffthreadVideo src={file(name+'.mov')} muted transparent playbackRate={rate}
    style={{...at(left,top),width:size,height:size*370/448}}/>;
}
function Rail({title,detail,dark=false}:{title:string;detail:string;dark?:boolean}) {
  return <div style={{...at(67,1126),width:946,color:dark?cream:black,borderTop:'2px solid currentColor',paddingTop:23}}>
    <div style={{font:'bold 36px '+sans,letterSpacing:-1}}>{title}</div>
    <div style={{marginTop:9,font:'33px/1.25 '+sans,letterSpacing:-.6}}>{detail}</div>
  </div>;
}
function Open() {
  const f=useCurrentFrame();
  return <AbsoluteFill style={{background:cream,color:black,overflow:'hidden'}}>
    <Header section="Dành cho macOS"/>
    <div style={{...at(60,183),font:'650 138px/.99 '+sans,letterSpacing:-9}}>Mèo gọi.</div>
    <div style={{...at(60,331),font:'italic 131px/1.14 '+serif,letterSpacing:-8,color:red,
      translate:'0 '+anim(f,1,16,22,0)+'px', opacity:anim(f,0,11,0,1)}}>Claude đợi.</div>
    <div style={{...at(192,552),width:682,height:536,borderRadius:'50%',background:'#e6dfc5',
      scale:anim(f,0,19,.86,1),transform:'rotate(-10deg)'}}/>
    <Pet name="wave" size={790} left={94} top={392} rate={1}/>
    <div style={{...at(68,1174),font:'44px/1.2 '+sans,letterSpacing:-1.5}}>Có lệnh cần bạn duyệt.</div>
    <div style={{position:'absolute',bottom:0,width:'100%',height:anim(f,67,75,0,1350),background:black}}/>
  </AbsoluteFill>;
}

type ShotProps = {name:string;width:number;height:number;rate?:number;zoom?:number;focusX?:number;focusY?:number};
function Shot({name,width,height,rate=1,zoom=1,focusX=.5,focusY=.45}:ShotProps) {
  return <div style={{width,height,overflow:'hidden',position:'relative',background:black}}>
    <OffthreadVideo muted src={file(name+'.mp4')} playbackRate={rate} style={{width:'100%',height:'100%',objectFit:'cover',
      transformOrigin:(focusX*100)+'% '+(focusY*100)+'%',scale:zoom}}/>
  </div>;
}
function Action({reply=false}:{reply?:boolean}) {
  const f=useCurrentFrame();
  // The clicks happen in the recording. Hold the camera steady while the native confirmation appears.
  const magnify=reply?anim(f,43,89,1,1.35):anim(f,15,54,1,1.65);
  const settled=reply?f>=109:f>=89;
  return <AbsoluteFill style={{background:reply?'#e3ecdf':cream,color:black}}>
    <Header section={reply?'Claude Code / Câu hỏi':'Claude Code / Xin phép'}/>
    <div style={{...at(61,reply?775:200),font:'680 111px/1 '+sans,letterSpacing:-6.5}}>
      {reply?'Chọn câu trả lời.':'Duyệt ngay'}<br/>
      <span style={{font:'italic 106px/1.15 '+serif,letterSpacing:-6,color:reply?'#386149':red}}>{reply?'Gửi từ notch.':'trên notch.'}</span>
    </div>
    <div style={{...at(38,reply?199:575),background:black,borderRadius:33,overflow:'hidden',padding:9,
      boxShadow:'0 22px 42px #19291f24'}}>
      <div style={{borderRadius:25,overflow:'hidden'}}><Shot name={reply?'reply':'allow'} width={986} height={438}
        rate={reply?1.16:.68} zoom={magnify} focusX={reply?.59:.89} focusY={reply?.70:.60}/></div>
    </div>
    <Rail title={reply?(settled?'Đã gửi câu trả lời':'Claude hỏi bạn chọn kiểu nào.'):(settled?'Đã duyệt lệnh':'Claude muốn chạy lệnh')}
      detail={reply?(settled?'Claude đã nhận lựa chọn Retro.':'Bốn lựa chọn hiện ngay trên notch.'):'npm run build && npm test'}/>
  </AbsoluteFill>;
}
function Live() {
  const f=useCurrentFrame();
  return <AbsoluteFill style={{background:black,color:cream}}>
    <Header section="Live Activity" dark/>
    <div style={{...at(61,209),font:'670 107px/1.04 '+sans,letterSpacing:-6}}>Bản build<br/>
      <span style={{font:'italic 108px/1.1 '+serif,color:lime,letterSpacing:-6}}>tới đâu rồi?</span></div>
    <div style={{...at(54,584),borderRadius:30,overflow:'hidden',border:'2px solid #647467'}}>
      <Sequence layout="none" durationInFrames={53}><Shot name="building" width={968} height={349}/></Sequence>
      <Sequence layout="none" from={53}><Shot name="passed" width={968} height={349} rate={1}/></Sequence>
    </div>
    <div style={{...at(67,1096),font:'bold 50px '+sans,letterSpacing:-2,color:lime}}>{f<53?'Đang build…':'Test đã đạt.'}</div>
    <div style={{...at(69,1170),font:'32px '+sans}}>Cập nhật trực tiếp trên notch.</div>
    <Sequence layout="none" durationInFrames={53}><Pet name="glasses" size={420} left={612} top={942} rate={.88}/></Sequence>
    <Sequence layout="none" from={53}><Pet name="cheer" size={420} left={612} top={942} rate={1}/></Sequence>
  </AbsoluteFill>;
}
function Tools() {
  const f=useCurrentFrame();
  const tray=f>=48;
  return <AbsoluteFill style={{background:tray?'#253c39':'#254238',color:cream}}>
    <Header section={tray?'Khay file':'Hạn mức AI'} dark/>
    <div style={{...at(64,212),font:'italic 105px/1.06 '+serif,letterSpacing:-5,color:lime}}>{tray?'Cất nhanh':'Liếc xem'}</div>
    <div style={{...at(63,326),font:'680 100px/1.06 '+sans,letterSpacing:-5}}>{tray?'một tệp.':'hạn mức AI.'}</div>
    <div style={{...at(38,575),borderRadius:26,overflow:'hidden',border:'6px solid #152820'}}>
      <Sequence layout="none" durationInFrames={48}><Shot name="usage" width={992} height={365} rate={.88}/></Sequence>
      <Sequence layout="none" from={48}><Shot name="tray" width={992} height={312} rate={.83}/></Sequence>
    </div>
    <Rail dark title={tray?'Kéo thả vào khay.':'Claude và Codex'} detail={tray?'Giữ tệp trên notch để dùng tiếp.':'Xem hạn mức còn lại ngay trong Roost.'}/>
  </AbsoluteFill>;
}
function End() {
  const f=useCurrentFrame();
  const lock=anim(f,47,66,0,1);
  return <AbsoluteFill style={{background:cream,color:black,overflow:'hidden'}}>
    <div style={{opacity:1-lock}}><Header section="Dành cho macOS"/></div>
    <div style={{...at(63,230),font:'italic 128px/1.05 '+serif,letterSpacing:-7,color:red,opacity:1-lock}}>Xong rồi!</div>
    <div style={{position:'absolute',inset:0,transformOrigin:'50% 60%',scale:1-lock*.24,translate:'0 '+(-218*lock)+'px'}}>
      <Pet name="cheer" size={786} left={112} top={360} rate={.71}/>
    </div>
    <div style={{position:'absolute',left:0,right:0,top:757,textAlign:'center',font:'800 192px/1.1 '+sans,letterSpacing:-15,opacity:lock,translate:'0 '+((1-lock)*32)+'px'}}>Roost</div>
    <div style={{position:'absolute',left:0,right:0,top:1022,textAlign:'center',font:'41px '+mono,letterSpacing:-2,opacity:lock}}>getroost.site</div>
  </AbsoluteFill>;
}
function Film() {
  return <AbsoluteFill style={{fontFamily:sans}}>
    <Audio src={file('roost-score.m4a')}/>
    <Track name="Bản quay thật">
      <Sequence name="Mèo gọi" from={0} durationInFrames={75}><Open/></Sequence>
      <Sequence name="Duyệt lệnh" from={75} durationInFrames={120}><Action/></Sequence>
      <Sequence name="Trả lời" from={195} durationInFrames={120}><Action reply/></Sequence>
      <Sequence name="Deploy" from={315} durationInFrames={105}><Live/></Sequence>
      <Sequence name="Hạn mức và khay" from={420} durationInFrames={108}><Tools/></Sequence>
      <Sequence name="Mèo mừng" from={528} durationInFrames={132}><End/></Sequence>
    </Track>
  </AbsoluteFill>;
}
export const RecordedFilmComposition = () => <Composition id="RoostRecordedVI" component={Film} width={1080} height={1350} fps={30} durationInFrames={660}/>;
