import {fork} from 'node:child_process'
import {once} from 'node:events'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const levels={
 normal:[],
 capped:['--max-opt=2'],
 early:['--invocation-count-for-turbofan=300']
}
const arms=['base','p0','same']
const rotate=(a,n)=>a.map((_,i)=>a[(i+n)%a.length])
for(let cohort=0;cohort<3;cohort++){
 for(const level of rotate(Object.keys(levels),cohort)){
  const children={}
  const samples=[]
  try{
   for(const arm of rotate(arms,cohort)){
    const child=children[arm]=fork('./node-arm.mjs',[arm],{execArgv:levels[level],env:{...process.env,RECORD:level+'-'+cohort}})
    child.on('exit',code=>{if(code)throw new Error('unexpected exit '+code)})
    assert.equal((await once(child,'message'))[0],'ready')
   }
   for(let i=0;i<14;i++){
    const one={}
    const order=rotate(arms,i+cohort)
    if((i+cohort)%2)order.reverse()
    for(const arm of order){
     const child=children[arm]
     const next=once(child,'message')
     child.send(i+cohort*2)
     one[arm]=(await next)[0]
    }
    assert.equal(new Set(Object.values(one).map(r=>r.sink)).size,1)
    if(i>=2)samples.push(one)
   }
   fs.writeFileSync('out/'+level+'-'+cohort+'.json',JSON.stringify({flags:levels[level],samples}))
   console.log(level,cohort,'ok')
  }finally{
   await Promise.all(Object.values(children).map(child=>{const done=once(child,'exit');child.disconnect();return done}))
  }
 }
}
