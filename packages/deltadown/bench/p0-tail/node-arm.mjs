// One V8 isolate per arm. No other version of the parser is imported.
import fs from 'node:fs'
import {getHeapStatistics} from 'node:v8'
import {options,decks} from './data.mjs'
import assert from 'node:assert/strict'
const arm=process.argv[2]
const {createIncrementalLexer}=await import('./builds/'+(arm==='same'?(process.env.SAME_BUILD??'base'):arm==='warm'?'p0':arm)+'.js')
const examples=Object.entries(decks).flatMap(([kind,items])=>items.map(({name,seq})=>({kind,name,seq})))
let sink=0
const now=performance.now.bind(performance)
function loop(seq,n,times){
 let at=0
 for(let j=0;j<n;j++){
  const stream=createIncrementalLexer(options)
  for(let i=0;i<seq.length;i++){
   const t=now()
   const tokens=stream.update(seq[i])
   times[at++]=(now()-t)*1000
   sink+=tokens.length
  }
 }
}
const scratch=new Float64Array(150)
if(arm==='warm'){
 const paths=JSON.parse(fs.readFileSync('out/paths.json'))
 // Warm all five failed probes in their real two-update contexts.
 const fallback=decks.web.flatMap(({name,seq})=>paths[name].filter(p=>p.probes.some(q=>!q[1])).map(p=>seq.slice(p.i-1,p.i+1)))
 assert.equal(fallback.length,5)
 for(let j=0;j<800;j++)for(const seq of fallback)loop(seq,1,scratch)
 sink=0
}
if(process.env.TRACING)console.log('PHASE normal warmup')
for(let j=0;j<(process.env.INTERPRET?8:125);j++)for(const {seq} of examples)loop(seq,1,scratch)
if(process.env.TRACING)console.log('PHASE measured blocks')
function run(i,n){
 const order=i%examples.length
const samples={}
for(let j=0;j<examples.length;j++){
 const {kind,name,seq}=examples[(order+j)%examples.length]
 const times=new Float64Array(seq.length*n)
 loop(seq,5,times)
 const cpu=process.threadCpuUsage()
 const start=getHeapStatistics().total_allocated_bytes
 const t=now()
 loop(seq,n,times)
 const wall=now()-t
 const used=getHeapStatistics().total_allocated_bytes-start
 const dt=process.threadCpuUsage(cpu)
 assert.ok(used>0)
 const batch=samples[kind]??={}
 batch[name]={calls:seq.length,wall:wall/n,cpu:(dt.user+dt.system)/n/1000,bytes:used/n,times}
}
for(const group of Object.values(samples)){
 const rows=Object.values(group)
 const vals=key=>rows.reduce((sum,r)=>sum+r[key],0)
 group.all={calls:vals('calls'),wall:vals('wall'),cpu:vals('cpu'),bytes:vals('bytes'),times:Float64Array.from(rows.flatMap(x=>Array.from(x.times)))}
 for(const r of Object.values(group)){
  const v=r.times.slice().sort()
  r.p95=v[Math.ceil(v.length*.95)-1]
  r.p99=v[Math.ceil(v.length*.99)-1]

 }
}
// Save unsorted values only after all six timers stop. Decode by index modulo sequence length.
if (process.env.RECORD) {
 for(const {name} of decks.web){
  const v=samples.web[name].times
  fs.appendFileSync('out/'+process.env.RECORD+'-'+arm+'.bin',Buffer.from(v.buffer))
 }
}
for (const group of Object.values(samples))for(const row of Object.values(group))delete row.times
return {arm,order,n,sink,samples}
}
if(process.env.TRACING){
 for(let i=0;i<14;i++){
  console.log('PHASE block',i)
  run(i,20)
 }
}else if(process.send){
 process.on('message',i=>process.send(run(i,20)))
 process.send('ready')
}else console.log(JSON.stringify(run(+process.argv[3],70)))
