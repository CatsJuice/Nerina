import {Aquarium} from './aquarium.js'

const $=id=>document.getElementById(id)
const canvas=$('tank'),panel=$('panel'),options=$('options')
const icons={
    pause:'<path d="M8 5v14M16 5v14" stroke-width="3"/>',
    play:'<path d="m7 4 12 8-12 8z" fill="currentColor"/>',
    full:'<path d="M9 4H4v5m11-5h5v5M4 15v5h5m6 0h5v-5"/>',
    exit:'<path d="M9 4v5H4m11-5v5h5M4 15h5v5m6 0v-5h5"/>',
    tune:'<path d="M3 7h4m4 0h10M3 17h10m4 0h4"/><circle cx="9" cy="7" r="2.3"/><circle cx="15" cy="17" r="2.3"/>',
    front:'<rect x="2" y="5.5" width="20" height="13" rx="2"/><path d="M6 15v-3m12 3v-3M6 9h12"/>',
    orbit:'<path d="M3 10a9 6 0 1 0 3-3.8M3 4v6h5"/><circle cx="12" cy="11" r="2"/>',
    close:'<path d="m6 6 12 12M6 18 18 6"/>',
    plus:'<path d="M5 12h14M12 5v14"/>',minus:'<path d="M5 12h14"/>',
    down:'<path d="m7 10 5 5 5-5"/>'
}
const icon=id=>'<svg viewBox="0 0 24 24" aria-hidden="true">'+icons[id]+'</svg>'
for(const id of ['tune','front','pause','full','exit','close']) $(id).innerHTML=icon(id)
$('tune').insertAdjacentHTML('beforeend','<span>调节</span>')
const species=['小丑鱼','蓝吊','黄金吊','皇帝神仙','镰鱼','蓝绿雀鲷','珊瑚美人','邦盖天竺鲷','锦鲤','琉金金鱼','霓虹灯鱼','神仙鱼','七彩神仙','孔雀鱼','暹罗斗鱼','斑马鱼']
const tints=['#ff9034','#367df8','#ffe030','#4fbae7','#ffd45f','#45cec3','#af86ed','#adb8c8','#e84538','#ff8246','#30dfef','#ecebf1','#eb7969','#f2ac4a','#2184d1','#d1b580']
const titles=['雨林沉木','青龙石景','珊瑚礁缸','暮光斗鱼','空缸']
const covers=['Planted','Stone','Reef','Twilight','Empty']
const habitats=['雨夜窗边','暖灯书房','晨光庭院']
const roomFiles=['Rain','Amber','Garden']
const key='nerina.viewer.1'
const clamp=(v,a,b)=>Math.max(a,Math.min(b,v))
let scenes,defaults,settings,index=0,viewer,loading=0,roomVersion=0,tab=0,expanded=-1
let dirty=true,immersive=false,previous=0,then=0,frames=0,saveTimeout,idleTimer
const prefs=()=>{try{return JSON.parse(localStorage.getItem(key))}catch{return null}}
function save(){
    try{localStorage.setItem(key,JSON.stringify({scenes,index}))}catch{}
}
function change(){
    dirty=true
    clearTimeout(saveTimeout)
    saveTimeout=setTimeout(save,200)
}
function node(tag,parent,name,text){
    const el=document.createElement(tag)
    if(name)el.className=name
    if(text!==undefined)el.textContent=text
    parent.append(el)
    return el
}
function button(parent,text,action,active){
    const b=node('button',parent,null,text)
    if(active!=null)b.setAttribute('aria-pressed',active)
    b.onclick=action
    return b
}
function titled(el,svg,text){
    el.innerHTML=icon(svg)
    el.title=text
    el.setAttribute('aria-label',text)
}
function message(text,retry){
    const status=$('status')
    status.hidden=!text
    status.textContent=text
    if(retry)button(status,'重新加载',()=>location.reload())
}
function controls(){
    const front=settings.yaw===0&&settings.pitch===0&&settings.zoom===1
    titled($('front'),front?'orbit':'front',front?'恢复斜角视图':'正视 16:9')
    titled($('pause'),settings.paused?'play':'pause',settings.paused?'继续游动':'暂停游动')
    $('population').textContent=titles[index]+' · '+settings.counts.reduce((a,b)=>a+b,0)+' 尾'
}
async function select(i,restore=false){
    const version=++loading
    roomVersion++
    const next=restore?structuredClone(defaults[i]):scenes[i]
    if(settings){
        next.paused=settings.paused
        next.fps=settings.fps
        next.quality=settings.quality
    }
    const delayed=setTimeout(()=>{if(version===loading)message('正在布置'+titles[i]+'…')},280)
    try{
        if(!await viewer.load(i,next))return
        scenes[i]=settings=next
        index=i
        expanded=-1
        for(const [j,b] of [...$('presets').children].entries())b.setAttribute('aria-pressed',i===j)
        previous=then=frames=0
        $('fps').textContent=settings.paused?'已暂停':'播放中'
        viewer.adaptation=1
        viewer.render(settings,0,immersive,!panel.hidden)
        document.body.dataset.ready='yes'
        message('')
        controls()
        if(!panel.hidden)renderPanel()
        change()
    }catch(e){
        if(version===loading){console.error(e);message('水族箱加载失败，请检查网络和浏览器的硬件加速。',true)}
    }finally{clearTimeout(delayed)}
}
let queued=false
function schedule(){
    if(!queued){queued=true;requestAnimationFrame(tick)}
}
function tick(now){
    queued=false
    if(document.hidden||!settings)return
    const period=1000/settings.fps
    if(dirty||(!settings.paused&&now-previous>=period-.7)){
        const delta=previous?now-previous:0
        viewer.render(settings,Math.min(.10,delta/1000),immersive,!panel.hidden)
        previous=now
        dirty=false
        if(!then)then=now
        frames++
        if(now-then>=1350){
            const fps=(frames-1)*1000/(now-then)
            if(!settings.paused){
                $('fps').textContent=Math.round(fps)+' FPS · '+canvas.width+' × '+canvas.height
                if(fps<settings.fps*.76) viewer.adaptation=Math.max(.56,viewer.adaptation-.1)
                if(fps>settings.fps*.94) viewer.adaptation=Math.min(1,viewer.adaptation+.035)
            }
            then=now;frames=1
        }
    }
    if(!settings.paused)schedule()
}
function wake(){
    if(!settings)return
    dirty=true
    if(settings.paused)schedule()
}
function pause(){
    if(!settings)return
    settings.paused=!settings.paused
    $('fps').textContent=settings.paused?'已暂停':'播放中'
    if(!settings.paused){previous=then=frames=0;schedule()}
    controls();change()
}
function togglePanel(open=panel.hidden){
    if(!settings)return
    panel.hidden=!open
    document.body.classList.toggle('editing',open)
    $('tune').setAttribute('aria-expanded',open)
    if(open)renderPanel()
    wake()
}
function hint(){
    document.body.classList.remove('idle')
    clearTimeout(idleTimer)
    if(immersive)idleTimer=setTimeout(()=>document.body.classList.add('idle'),2300)
}
function setImmersive(on){
    immersive=on
    document.body.classList.toggle('immersive',on)
    togglePanel(false)
    hint()
}
async function fullscreen(){
    if(!settings)return
    if(immersive){
        if(document.fullscreenElement) await document.exitFullscreen()
        setImmersive(false)
    }else{
        setImmersive(true)
        try{await document.documentElement.requestFullscreen?.()}catch{/* Inline immersion on iOS and embedded previews. */}
    }
}
function moveCamera(yaw,pitch,zoom){
    if(!settings)return
    Object.assign(settings,{yaw:clamp(yaw,-45,45),pitch:clamp(pitch,-8,23),zoom:clamp(zoom,.75,2.2)})
    controls();change();wake()
}
$('front').onclick=()=>{
    if(!settings)return
    const s=defaults[index]
    if(settings.yaw===0&&settings.pitch===0&&settings.zoom===1)moveCamera(s.yaw,s.pitch,1)
    else moveCamera(0,0,1)
    if(!panel.hidden&&tab===3)renderPanel()
}
$('full').onclick=$('exit').onclick=fullscreen
$('pause').onclick=pause
$('tune').onclick=()=>togglePanel()
$('reset').onclick=()=>select(index,true)
$('close').onclick=()=>togglePanel(false)
document.onfullscreenchange=()=>setImmersive(!!document.fullscreenElement)
document.addEventListener('pointermove',hint)
document.onvisibilitychange=()=>{previous=then=frames=0;if(!document.hidden){wake();if(!settings?.paused)schedule()}}
window.onresize=wake
window.onpagehide=()=>{if(settings)save()}
window.onkeydown=e=>{
    if(!settings||e.metaKey||e.ctrlKey||e.altKey)return
    if(e.key==='Escape'){if(immersive)setImmersive(false);else togglePanel(false);return}
    if(e.target.matches('input')||(e.key===' '&&e.target.matches('button')))return
    const {yaw,pitch,zoom}=settings
    switch(e.key.toLowerCase()){
        case ' ':pause();break
        case 'f':fullscreen();break
        case 'arrowleft':moveCamera(yaw-4,pitch,zoom);break
        case 'arrowright':moveCamera(yaw+4,pitch,zoom);break
        case 'arrowup':moveCamera(yaw,pitch+3,zoom);break
        case 'arrowdown':moveCamera(yaw,pitch-3,zoom);break
        case '+':case '=':moveCamera(yaw,pitch,zoom+.1);break
        case '-':moveCamera(yaw,pitch,zoom-.1);break
        default:return
    }
    e.preventDefault()
}
const pointers=new Map()
const distance=()=>{const [a,b]=pointers.values();return Math.hypot(a.clientX-b.clientX,a.clientY-b.clientY)}
canvas.onpointerdown=e=>{
    if(!settings)return
    canvas.setPointerCapture(e.pointerId)
    pointers.set(e.pointerId,e)
}
canvas.onpointermove=e=>{
    if(!pointers.has(e.pointerId))return
    const old=pointers.get(e.pointerId)
    const d=pointers.size===2?distance():0
    pointers.set(e.pointerId,e)
    const {yaw,pitch,zoom}=settings
    if(d>1)moveCamera(yaw,pitch,zoom*distance()/d)
    else if(pointers.size===1)moveCamera(yaw-(e.clientX-old.clientX)*.17,pitch+(e.clientY-old.clientY)*.13,zoom)
}
canvas.onlostpointercapture=canvas.onpointercancel=canvas.onpointerup=e=>{
    pointers.delete(e.pointerId)
    if(!panel.hidden&&tab===3)renderPanel()
}
canvas.onwheel=e=>{
    if(!settings)return
    e.preventDefault()
    moveCamera(settings.yaw,settings.pitch,settings.zoom*Math.exp(-.0011*e.deltaY*(e.deltaMode===1?20:1)))
    if(!panel.hidden&&tab===3)renderPanel()
}
canvas.ondblclick=()=>$('front').click()

function heading(text){node('h2',options,null,text)}
function repaint(){change();wake();controls()}
function dial(text,obj,k,min,max,format='%',step=.01){
    const row=node('div',options,'row')
    const label=node('label',row)
    node('span',label,null,text)
    const input=node('input',label)
    Object.assign(input,{type:'range',min,max,step,value:obj[k]})
    const out=node('output',row)
    function show(){out.value=format==='%'?Math.round(obj[k]*100)+'%':Number(obj[k].toFixed(2))+format}
    input.oninput=()=>{obj[k]=+input.value;show();repaint()}
    show()
}
function choose(values,selected,action,images=null){
    const row=node('div',options,images?'swatches':'choice')
    values.forEach((value,i)=>{
        const b=button(row,value,()=>action(i),i===selected)
        if(images)b.style.backgroundImage='linear-gradient(transparent 30%,#000c),url("./assets/'+images[i]+'.webp")'
    })
}
function renderPanel(keep=false){
    const scroll=keep?options.scrollTop:0
    const s=settings
    options.replaceChildren()
    for(const [i,b] of [...$('tabs').children].entries())b.setAttribute('aria-pressed',tab===i)
    const slider=(title,k,a=0,b=2,unit='%')=>dial(title,s,k,a,b,unit)
    const redraw=()=>{repaint();renderPanel(true)}
    if(tab===0){
        heading('缸外背景')
        choose(habitats,s.backdrop,async i=>{
            const version=++roomVersion
            try{
                const tex=await viewer.photo(i)
                if(version===roomVersion&&s===settings){
                    viewer.u.photo.value=tex;s.backdrop=i;redraw()
                }
            }catch{message('未能加载房间素材。',true)}
        },roomFiles)
        slider('房间亮度','roomLight',.15,1.6)
        slider('背景虚化','roomBlur',0,1)
        slider('动态效果','roomMotion',0,1)
        heading('缸内水色')
        choose(['清澈','深蓝','暖阳','月夜'],s.palette,i=>{s.palette=i;redraw()})
        slider('水位','level',2.71,3.59,'')
        slider('清澈度','clarity',.35,1.8)
        slider('玻璃反光','glass',0,1.5)
        slider('水流','current')
        slider('气泡','bubbles')
        slider('悬浮颗粒','particles')
    }else if(tab===1){
        slider('游速','speed',.1,2,'×')
        slider('集群程度','schooling',0,1)
        for(const k of [8,9,10,11,12,13,14,15,0,1,2,3,4,5,6,7]){
            if(k===8||k===0)heading(k?'淡水鱼':'海水鱼')
            const line=node('div',options,'line')
            const b=button(line,'',()=>{expanded=expanded===k?-1:k;renderPanel(true)})
            b.setAttribute('aria-expanded',expanded===k)
            node('i',b).style.backgroundColor=tints[k]
            b.append(species[k]);b.insertAdjacentHTML('beforeend',icon('down'))
            const counter=node('div',line,'counter')
            for(const d of [-1,1]){
                const act=button(counter,'',()=>{s.counts[k]=clamp(s.counts[k]+d,0,16);redraw()})
                titled(act,d===1?'plus':'minus',(d===1?'增加':'减少')+species[k])
                act.disabled=d===1?s.counts[k]>=16:s.counts[k]===0
                if(d===-1)node('output',counter,null,s.counts[k])
            }
            if(expanded===k){
                dial('体型',s.sizes,k,.5,1.6,'×');dial('游速',s.paces,k,.4,1.6,'×');dial('游层',s.depths,k,-1,1)
            }
        }
    }else if(tab===2){
        slider('整体亮度','brightness',.35,1.7)
        slider('环境光','sunPower')
        slider('光束','rays')
        slider('水波焦散','caustics')
        s.lamps.forEach((lamp,i)=>{
            const row=node('div',options,'row')
            const label=node('label',row)
            const on=node('input',label)
            Object.assign(on,{type:'checkbox',checked:lamp.enabled})
            label.append('射灯 '+(i+1))
            on.onchange=()=>{lamp.enabled=on.checked;repaint()}
            const color=node('input',row)
            color.type='color';color.setAttribute('aria-label','射灯 '+(i+1)+' 颜色')
            color.value='#'+lamp.rgb.map(v=>Math.round(v*255).toString(16).padStart(2,'0')).join('')
            color.oninput=()=>{lamp.rgb=color.value.slice(1).match(/../g).map(v=>parseInt(v,16)/255);repaint()}
            dial('强度',lamp,'power',0,3)
            dial('光锥角度',lamp,'angle',10,65,'°',1)
        })
        if(!s.lamps.length)heading('空缸使用环境光照明')
    }else{
        heading('视角')
        choose(['正视 16:9','初始视角'],-1,i=>{const a=defaults[index];moveCamera(i?a.yaw:0,i?a.pitch:0,1);renderPanel(true)})
        slider('左右旋转','yaw',-45,45,'°')
        slider('俯仰','pitch',-8,23,'°')
        slider('缩放','zoom',.75,2.2,'×')
        heading('画质')
        choose(['节能','均衡','高清','原生'],s.quality,i=>{s.quality=i;viewer.adaptation=1;redraw()})
        heading('帧率上限')
        choose(['15','24','30','60'],[15,24,30,60].indexOf(s.fps),i=>{s.fps=[15,24,30,60][i];redraw()})
        heading('场景')
        const row=node('div',options,'choice')
        button(row,'从空缸开始',()=>select(4,true))
        button(row,'导出到 Mac',()=>{
            const a=node('a',document.body)
            a.href=URL.createObjectURL(new Blob([JSON.stringify(s,null,2)],{type:'application/json'}))
            a.download='Nerina-'+titles[index]+'.json';a.click();a.remove()
            setTimeout(()=>URL.revokeObjectURL(a.href),1000)
        })
    }
    options.scrollTop=scroll
}

async function start(){
    defaults=await (await fetch('./assets/presets.json')).json()
    const saved=prefs()
    scenes=structuredClone(defaults)
    if(saved?.scenes?.length===5&&saved.scenes.every((s,i)=>s?.seed===defaults[i].seed&&s.counts?.length===16&&s.counts.every(n=>Number.isInteger(n)&&n>=0&&n<=16))){
        scenes=saved.scenes
        if(Number.isInteger(saved.index)&&scenes[saved.index])index=saved.index
    }else if(matchMedia('(prefers-reduced-motion: reduce)').matches) scenes[index].paused=true
    viewer=new Aquarium(canvas)
    canvas.onwebglcontextlost=e=>{e.preventDefault();message('图形设备已暂停。',true)}
    canvas.onwebglcontextrestored=()=>location.reload()
    titles.slice(0,4).forEach((title,i)=>{
        const b=button($('presets'),'',()=>select(i),false)
        b.className='preset'
        const img=node('img',b);img.src='./assets/'+covers[i]+'.webp';img.alt=''
        b.append(title)
    })
    ;['环境','鱼群','灯光','视角'].forEach((title,i)=>button($('tabs'),title,()=>{tab=i;renderPanel()},false))
    await select(index)
    if(settings)schedule()
}
start().catch(e=>{console.error(e);message('当前无法运行实时水族箱。请使用支持 WebGL 2 的浏览器并开启硬件加速。',true)})
