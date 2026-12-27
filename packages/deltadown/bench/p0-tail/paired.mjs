import {fork} from 'node:child_process'
import {once} from 'node:events'
import fs from 'node:fs'
import assert from 'node:assert/strict'
for(const name of fs.readdirSync('out'))assert.ok(!name.endsWith('.bin'),'Use a clean output directory')
const keys=['base','p0','p2','combined','same']
const data=[]
const order=i=>{const seq=[0,1,4,2,3].map(n=>keys[(n+i)%5]);return (i%10<5?seq:seq.reverse())}
for(let id=0;id<5;id++){
 const children={}
 try{
  for(const key of order(id)){
   const child=children[key]=fork('./node-arm.mjs',[key],{env:{...process.env,SAME_BUILD:'combined',RECORD:String(id)}})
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

const {rawSamples}=JSON.parse(fs.readFileSync('out/metadata.json'))
const blockSize=Object.values(rawSamples.web).reduce((sum,n)=>sum+n,0)*rawSamples.repetitions*8
assert.equal(data.length,50)
for(let id=0;id<rawSamples.sets;id++)for(const arm of keys){
 assert.equal(fs.statSync('out/'+id+'-'+arm+'.bin').size,rawSamples.blocksPerSet*blockSize)
}
const median=values=>{const v=values.sort((a,b)=>a-b);return (v[24]+v[25])/2}
const summary={}
for(const [arm,ref] of [['p2','combined'],['same','combined'],['p2','base'],['combined','base'],['p0','base']]){
 const pair=summary[arm+' vs '+ref]={}
 for(const deck of ['web','raw']){
  const rows=pair[deck]={}
  for(const name of Object.keys(data[0][arm].samples[deck])){
   const row=rows[name]={}
   for(const metric of ['p95','p99','cpu','wall','bytes']){
    row[metric]=median(data.map(r=>100*(r[arm].samples[deck][name][metric]/r[ref].samples[deck][name][metric]-1)))
   }
  }
 }
 console.log(arm,'vs',ref,'web median paired change (%)',pair.web.all)
}
fs.writeFileSync('out/median-paired-percent.json',JSON.stringify(summary))
