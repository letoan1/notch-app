// Render from design/promo: ./node_modules/.bin/remotion render src/LaunchFilm.tsx RoostFilm ../video/roost-film-vi.mp4
import React from 'react';
import { AbsoluteFill, Audio, Composition, Img, registerRoot, staticFile, useCurrentFrame } from 'remotion';

const fps = 30;
const frames = 840;
const sans = 'system-ui, sans-serif';
const mono = 'Menlo, monospace';
const blend = (a: number, b: number, k: number) => a + (b - a) * k;
function ramp(f: number, a: number, b: number) {
  const t = Math.max(0, Math.min(1, (f - a) / (b - a)));
  return t * t * (3 - 2 * t);
}
const shots = [
  { f: 0, line: 'Claude đang đợi', accent: 'bạn bấm duyệt.', note: 'Roost đưa yêu cầu lên ngay notch của MacBook.', color: '#ffc295', backdrop: '#714653' },
  { f: 141, line: 'Bấm một cái,', accent: 'build chạy tiếp.', note: 'Duyệt lệnh Claude Code ngay tại cửa sổ đang làm việc.', color: '#ffbd8b', backdrop: '#8b4d52' },
  { f: 262, line: 'Build tới đâu,', accent: 'liếc là biết.', note: 'Live Activity cập nhật tiến độ trên notch.', color: '#b2e5d1', backdrop: '#326461' },
  { f: 381, line: 'File đang dùng?', accent: 'Cất lên đây.', note: 'Thả vào khay, rồi kéo ra khi cần gửi.', color: '#c0d4ff', backdrop: '#495e8b' },
  { f: 511, line: 'Đổi bài hát.', accent: 'Xem lịch hẹn.', note: 'Nhạc và lịch nằm cạnh nhau trên một bảng nhỏ.', color: '#ffc8d9', backdrop: '#844f6c' },
  { f: 639, line: 'Hôm nay nghe', accent: 'kiểu cassette.', note: 'Đổi giao diện cho chính chiếc notch của bạn.', color: '#f4d39d', backdrop: '#856343' },
];
const ui = (name: string) => staticFile('ui/' + name + '.png');
const cursor = (x: number, y: number, scale = 1) => (
  <svg viewBox="0 0 32 40" width={39} height={49} style={{ position: 'absolute', left: x, top: y, transformOrigin: '0 0', transform: 'scale(' + scale + ')' }}>
    <path d="M2 2L28 20L17 22L12 37Z" fill="#fff6d8" stroke="#291f22" strokeWidth="2.4" strokeLinejoin="round" />
  </svg>
);
const pet = (name: string, size: number, x: number, y: number, angle: number) => (
  <Img src={ui(name)} style={{position:'absolute', left:x, top:y, width:size, transform:'rotate(' + angle + 'deg)'}} />
);

function ProductScreen({index, f}: {index:number; f:number}) {
  const shot = shots[index];
  const local = f - shot.f;
  const perm = index < 2;
  const live = index === 2;
  const tray = index === 3;
  const music = index >= 4;
  const press = ramp(local, 33, 47);
  const drop = ramp(local, 13, 52);
  const incoming = index === 0 ? ramp(local, 0, 19) : 1;
  const panelName = perm ? 'standard-perm' : live ? (local < 60 ? 'live-building' : 'live-tests') :
    tray ? 'standard-tray' : index === 5 ? 'cassette-media' : 'standard-media';
  const scale = live ? 1.02 : blend(.71, .79, ramp(local, 0, 88));
  // Both captures are centred on x=840 in their original 1680px canvas.
  const left = 540 - 840 * scale;
  const top = live ? -37 : 0;
  const allowX = left + 1334 * scale;
  const allowY = top + 334 * scale;
  const result = index === 1 && local >= 48;
  const dismiss = result ? ramp(local, 50, 63) : 0;
  return (
    <div style={{position:'absolute', left:37, right:37, top:510, height:758, border:'3px solid #aaa8b5', borderRadius:48,
      background:'#111016', padding:13, boxShadow:'0 20px 60px #08071577',
      transform:'perspective(1700px) rotateX(' + (1-incoming)*8 + 'deg) translateY(' + (1-incoming)*38 + 'px)'}}>
      <div style={{position:'relative', width:'100%', height:'100%', borderRadius:33, overflow:'hidden', background:
        'radial-gradient(ellipse at 72% 77%, '+shot.backdrop+' 0, transparent 55%), linear-gradient(145deg,#29293d,#58475f 55%,#24243f)'}}>
        <div style={{position:'absolute', left:-200, top:315, width:1510, height:700, borderRadius:'50%', border:'2px solid #e6bdcb55', transform:'rotate(-17deg)', boxShadow:'0 -24px 80px #eed0d419'}} />
        <div style={{position:'absolute', left:0, right:0, height:33, background:'#ffffff20'}} />
        <div style={{position:'absolute', width:1080, left:'50%', marginLeft:-540, top:0, height:'100%'}}>
          <div style={{position:'absolute', left:27, right:27, top:0, height:352, overflow:'hidden', clipPath:'inset(0px '+(1-incoming)*310+'px '+(1-incoming)*300+'px round 0 0 40px 40px)'}}>
            <Img src={ui(panelName)} style={{position:'absolute', left:left-27, top, width:1680*scale,
              transformOrigin:'50% 0', transform:'scale('+blend(1,.3,dismiss)+','+blend(1,.08,dismiss)+')',opacity:1-dismiss}} />
            {result && <div style={{position:'absolute',left:'50%',marginLeft:-96,top:0,width:192,height:31,background:'#08080a',borderRadius:'0 0 14px 14px',opacity:dismiss}}/>}
          </div>
          {live && pet(local < 60 ? 'pet-thinking' : 'pet-done', 385, 650, 335 + 5*Math.cos(local/9), 0)}
          {perm && <>
            <div style={{position:'absolute', left:100, top:380, width:760, height:340, borderRadius:24, background:'#211e2be8', boxShadow:'0 18px 45px #100a1e66', overflow:'hidden'}}>
              <div style={{height:48, background:'#383141', display:'flex', alignItems:'center', padding:'0 20px', gap:9}}>
                {['#f28780','#f2c570','#86cda5'].map(c=><i key={c} style={{width:13,height:13,borderRadius:'50%',background:c}}/>)}
                <span style={{font:'19px '+mono, color:'#d8cbda', marginLeft:18}}>my-app</span>
              </div>
              <div style={{padding:'32px 30px', font:'26px/1.75 '+mono, color:'#eee5e5'}}>
                <div><span style={{color:shot.color}}>❯</span> npm run build &amp;&amp; npm test</div>
                <div style={{color:result?'#a5edc5':'#c7b7c8'}}>{result ? '✓ Permission granted' : 'Waiting for permission…'}</div>
                {result && <div style={{color:'#a5edc5'}}>▸ Building…</div>}
              </div>
            </div>
            {index === 1 && <>
              <div style={{position:'absolute', left:allowX-40, top:allowY-29, width:80, height:58, borderRadius:40, border:'4px solid #fff4c6',
                opacity:ramp(local,25,37)*(1-ramp(local,50,66)),transform:'scale('+blend(1,1.7,ramp(local,48,66))+')'}}/>
              {cursor(blend(733,allowX,press),blend(435,allowY,press),local>=44 && local<51?.78:1)}
            </>}
          </>}
          {live && <div style={{position:'absolute', left:89, top:390, color:'#fff3eb', font:'500 35px/1.4 '+mono}}>
            roost live<br/><span style={{color:'#b2e5d1'}}>{local < 60 ? '● Building' : '● Running tests'}</span>
          </div>}
          {tray && <>
            <div style={{position:'absolute', left:blend(190,785,drop), top:blend(456,110,drop), opacity:1-ramp(local,45,54),
              transform:'rotate('+blend(-11,3,drop)+'deg) scale('+blend(1,.45,drop)+')', padding:'24px 30px', borderRadius:16, color:'#39304c', background:'#fff3ec', font:'bold 32px '+sans}}>pitch-deck.pdf</div>
            {cursor(blend(340,803,drop),blend(507,135,drop),1)}
          </>}
          {music && <div style={{position:'absolute', bottom:80, left:110, right:110, height:120, display:'flex', alignItems:'center', justifyContent:'center', gap:7}}>
            {Array.from({length:47},(_,i)=><i key={i} style={{width:9,borderRadius:8, background:shot.color, height:12+80*Math.pow(Math.sin(i*.51+local*.09)*Math.cos(i*.13-local*.03),2)}}/>)}
          </div>}
        </div>
      </div>
    </div>
  );
}

function Film() {
  const f=useCurrentFrame();
  let index=0;
  for (let i=1; i<shots.length; i++) if (shots[i].f<=f) index=i;
  const shot=shots[index], local=f-shot.f;
  const end=f>=744;
  const ink='#faf1e5';
  const close=ramp(f,744,766);
  return (
    <AbsoluteFill style={{fontFamily:sans, color:ink, overflow:'hidden', background:
      'radial-gradient(ellipse at 94% 90%, '+shot.backdrop+' 0, transparent 60%), #211f2c'}}>
      <Audio src={staticFile('launch-score.m4a')}/>
      {!end ? <>
        <div style={{position:'absolute', top:60, left:67, right:68, display:'flex', justifyContent:'space-between', alignItems:'center'}}>
          <span style={{font:'bold 47px Georgia,serif', letterSpacing:-2}}>Roost</span><span style={{font:'25px '+mono, color:'#ded3d6'}}>macOS</span>
        </div>
        <div style={{position:'absolute', left:62, right:46, top:166, font:'700 89px/1.16 '+sans, letterSpacing:-4}}>
          <div style={{transform:'translateY('+ (1-ramp(local,-4,10))*18 +'px)'}}>{shot.line}</div>
          <div style={{fontFamily:'Georgia,serif', fontStyle:'italic', color:shot.color, transform:'translateX('+ (1-ramp(local,-3,12))*35 +'px)'}}>{shot.accent}</div>
        </div>
        <div style={{position:'absolute', left:67, right:45, top:411, font:'500 31px/1.35 '+sans}}>{shot.note}</div>
        <ProductScreen index={index} f={f}/>
      </> : <AbsoluteFill style={{alignItems:'center', justifyContent:'center', background:'radial-gradient(ellipse at 50% 38%, #5d4a5c, #211f2c 66%)'}}>
        <Img src={staticFile('icon.png')} style={{width:204, height:204, transform:'scale('+blend(.72,1,close)+') rotate('+blend(-7,0,close)+'deg)'}}/>
        <div style={{font:'bold 176px/1.2 Georgia,serif', letterSpacing:-9}}>Roost</div>
        <div style={{font:'40px '+sans, color:'#f1d7c2'}}>Dành cho macOS</div>
        <div style={{position:'absolute', bottom:177, font:'bold 46px '+sans, color:'#ffc295'}}>getroost.site</div>
      </AbsoluteFill>}
    </AbsoluteFill>
  );
}
const Root = () => <Composition id="RoostFilm" width={1080} height={1350} fps={fps} durationInFrames={frames} component={Film}/>;
registerRoot(Root);
