import {fork} from 'node:child_process'
import {once} from 'node:events'
import fs from 'node:fs'
import assert from 'node:assert/strict'
for(const name of fs.readdirSync('out'))assert.ok(!name.endsWith('.bin'),'Use a clean output directory')
const keys=['base','p0','p1','combined','same']
const data=[]
const order=i=>{const seq=[0,1,4,2,3].map(n=>keys[(n+i)%5]);return (i%10<5?seq:seq.reverse())}
for(let id=0;id<5;id++){
 const children={}
 try{
  for(const key of order(id)){
   const child=children[key]=fork('./node-arm.mjs',[key],{env:{...process.env,RECORD:String(id)}})
   child.on('exit',code=>{if(code)throw new Error('child exited '+code)})
   assert.equal((await once(child,'message'))[0],'ready')
  }
  for(let i=0;i<12;i++){
   const block={}
   for(const key of order(i+2*id)){
    const child=children[key]
    const p=once(child,'message')
    child.send(i+id*2)
    block[key]=(await p)[0]
   }
   assert.equal(new Set(Object.values(block).map(r=>r.sink)).size,1)
   if(i<2)continue
   data.push(block)
   fs.writeFileSync('out/paired.json',JSON.stringify({node:process.version,v8:process.versions.v8,batches:id+1,data}))
  }
  console.log('finished set',id+1,data.length)
 } finally{
  await Promise.all(Object.values(children).map(child=>{const result=once(child,'exit');child.disconnect();return result}))
 }
}

const median=values=>{const v=values.sort((a,b)=>a-b);return (v[24]+v[25])/2}
for(const key of keys.slice(1)){
 const diff=(metric,b)=>median(data.map(r=>100*(r[key].samples.web.all[metric]/r[b].samples.web.all[metric]-1))).toFixed(2)
 console.log(key,'web vs base: p95, p99, cpu, allocation',...['p95','p99','cpu','bytes'].map(m=>diff(m,'base')),'p99 vs A/A',diff('p99','same'))
}
