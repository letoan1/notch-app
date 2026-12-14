#include <metal_stdlib>
using namespace metal;

// A bevelled graphite body, anodised rim and five raised signal bars from Roost's icon.
float roundedBox(float3 p,float3 b,float r){
  float3 q=abs(p)-b+r;
  return length(max(q,0.0f))+min(max(q.x,max(q.y,q.z)),0.0f)-r;
}
float2 scene(float3 p,float assembly){
  float2 hit=float2(roundedBox(p,float3(2.09,1.47,.34),.31),0);
  float border=roundedBox(p-float3(0,0,.006),float3(2.102,1.481,.28),.265);
  if(border<hit.x)hit=float2(border,1);
  const float h[5]={.35,.64,1.03,.76,.44};
  for(int j=0;j<5;j++){
    float delay=saturate((assembly-float(j)*.055)/.75);
    float rise=(1-delay)*(1-delay);
    float3 q=p-float3((j-2)*.526,-.64+h[j]+rise*.45,.361+rise*(.68+.28*sin(1.6*j)));
    float halfLine=max(0.f,h[j]-.156);
    q.y-=clamp(q.y,-halfLine,halfLine);
    float d=length(q)-.156;
    if(d<hit.x)hit=float2(d,2+j);
  }
  return hit;
}
float3 studio(float3 r) {
  float3 value=mix(float3(.055,.039,.095),float3(.45,.48,.69),r.y*.5+.5);
  float soft=pow(saturate(dot(r,normalize(float3(-.65,.74,.32)))),18.);
  float strip=exp(-pow((r.y-.4-r.x*.2)*9.,2.))*smoothstep(-.4,.2,r.z);
  float edge=pow(saturate(dot(r,normalize(float3(.87,-.22,.40)))),10.);
  return value+soft*2.5+strip*1.65+edge*float3(1.2,.46,.23);
}
kernel void film(device uchar4 *out [[buffer(0)]], constant float4 &info [[buffer(1)]],uint2 id [[thread_position_in_grid]]) {
  uint W=uint(info.x),H=uint(info.y);
  if(id.x>=W||id.y>=H)return;
  float time=info.z, a=smoothstep(0.,1.95,time);
  float yaw=mix(-1.08,.28,a)+.21*sin(time*1.1);
  float pitch=mix(.22,.33,a)+.10*cos(time*.9);
  float dist=mix(4.7,7.9,a);
  float3 target=float3(mix(-.32,0.,a),.03,.15);
  float3 cam=target+dist*float3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch));
  float3 front=normalize(target-cam), side=normalize(cross(front,float3(0,1,0))),up=cross(side,front);
  float3 rgb=0; float alpha=0;
  for(int sample=0;sample<2;sample++){
    float off=sample==0?.24:.76;
    float2 uv=(float2(id)+float2(off,1-off)-float2(W,H)*.5)/float(H);
    float3 ray=normalize(front*1.9+side*uv.x-up*uv.y);
    float travel=0; float2 s;float3 p;
    for(int i=0;i<72;i++){p=cam+ray*travel;s=scene(p,a);if(s.x<.0014||travel>14.)break;travel+=s.x*.92;}
    if(travel>14.||s.x>.005)continue;
    float e=.0013;
    float3 n=normalize(float3(scene(p+float3(e,0,0),a).x-scene(p-float3(e,0,0),a).x,scene(p+float3(0,e,0),a).x-scene(p-float3(0,e,0),a).x,scene(p+float3(0,0,e),a).x-scene(p-float3(0,0,e),a).x));
    float3 l=normalize(float3(-.38,.78,.70)),r=reflect(ray,n);
    float ndv=saturate(dot(n,-ray));float fres=pow(1-ndv,4.);
    float3 base=float3(.018,.023,.035);
    if(s.y==1)base=float3(.37,.32,.49);
    if(s.y>=2)base=mix(float3(1.,.23,.045),float3(.93,.065,.42),smoothstep(-.62,.96,p.y));
    float ao=1.;
    for(int t=1;t<=3;t++){float d=t*.09;ao-=(d-scene(p+n*d,a).x)*(.9/t);}
    float3 gloss=studio(r);
    float3 col=base*(.45+.62*saturate(dot(n,l)))*saturate(ao);
    col+=gloss*(s.y<1?.10:s.y<2?.78:.24)*(s.y>=2?mix(base,float3(1.),.38):float3(1.));
    col+=gloss*(.13+.59*fres)*fres;
    col=pow(col/(.74+col),float3(.4545));
    rgb+=col; alpha+=1.;
  }
  out[id.y*W+id.x]=uchar4(float4(saturate(rgb/max(alpha,1.))*255.,alpha*127.5));
}
