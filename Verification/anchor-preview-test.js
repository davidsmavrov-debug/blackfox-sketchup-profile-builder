const fs=require('fs'), assert=require('assert'), path=require('path');
const html=fs.readFileSync(path.join(__dirname,'../Source/blackfox_profile_builder_public/dialog.html'),'utf8');
const code=html.match(/function preview\(\)\{[^\n]*\}/)[0];
const attrs={},els={}; function $(id){return els[id]||=( {setAttribute:(k,v)=>(attrs[id]||={})[k]=Number.isNaN(+v)?v:+v,classList:{toggle(){}}});}
let settings={sx:1,sy:1,mirror:false,rotation:0,ox:0,oy:0,anchor:'origin'};
function val(k){return settings[k]}
let current={points:[[[-20,-10],[40,-10],[40,30],[-20,30]]],open:false};
let preview=eval('('+code+')');
let count=0;
function near(a,b){assert(Math.abs(a-b)<0.002, a+' != '+b)}
for(const anchor of ['origin','0,0','0.5,0','1,0','0,0.5','0.5,0.5','1,0.5','0,1','0.5,1','1,1']) {
 for(const [rotation,mirror,ox,oy,sx,sy] of [[0,false,0,0,1,1],[90,false,0,0,1,1],[37,true,125,-80,1.3,0.7]]) {
 Object.assign(settings,{anchor,rotation,mirror,ox,oy,sx,sy}); preview();
 const p=attrs.shape.d.match(/-?\d+(?:\.\d+)?/g).map(Number);
 const p0=[p[0],p[1]], p1=[p[2],p[3]];
 const px=attrs['anchor-dot'].cx,py=attrs['anchor-dot'].cy;
 const a=anchor==='origin'?[0,0]:anchor.split(',').map(Number).map((v,i)=>i===0?-20+60*v:-10+40*v);
 const t=rotation*Math.PI/180, c=Math.cos(t),s=Math.sin(t);
 const x=(-20-a[0])*sx*(mirror?-1:1),y=(-10-a[1])*sy;
 const f=Math.hypot(p1[0]-p0[0],p1[1]-p0[1])/(60*sx);
 near(p0[0],px+(x*c-y*s+ox)*f); near(p0[1],py-(x*s+y*c+oy)*f);
 near(attrs['anchor-h'].y1,py); near(attrs['anchor-v'].x1,px);
 assert(px>=60-0.01&&px<=540+0.01&&py>=25-0.01&&py<=175+0.01);
 count++;
 }
}
console.log(count+' anchor scenarios passed (all ten anchors, rotation, mirroring, offset, scale).');
