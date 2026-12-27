import {createHash} from 'node:crypto'
import {cpus,release} from 'node:os'
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {Marked} from 'marked'
import {decks,options} from './data.mjs'
import {createMarkdownExtension} from './builds/base.js'
const source=k=>fs.readFileSync('builds/'+k+'.js','utf8')
const expected=JSON.parse(fs.readFileSync('digests.json'))
const hashes=Object.fromEntries(Object.keys(expected).map(k=>[k,createHash('sha256').update(source(k)).digest('hex')]))
const meta={hashes,node:process.version,v8:process.versions.v8,platform:process.platform,arch:process.arch,release:release(),cpu:cpus()[0].model,job:process.env.LABEL}
meta.revisions=JSON.parse(fs.readFileSync('out/revisions.json'))
meta.driver=process.env.GITHUB_SHA
meta.run=process.env.GITHUB_RUN_ID
meta.attempt=process.env.GITHUB_RUN_ATTEMPT
meta.corpusSha256=createHash('sha256').update(fs.readFileSync('streams.json')).digest('hex')
meta.control={same:'combined'}
meta.rawSamples={
  format:'Float64 microseconds, native byte order',files:'{set}-{arm}.bin',
  sets:5,blocksPerSet:12,discardFirstPerSet:2,repetitions:20,
  web:Object.fromEntries(decks.web.map(({name,seq})=>[name,seq.length]))
}
console.log(meta)
fs.writeFileSync('out/metadata.json',JSON.stringify(meta))
assert.deepEqual(hashes,expected)
assert.equal(meta.corpusSha256,'bd1ea03f08a9374bcfca294d0d369c78dcc56bd8536b90bbb66f8d02fbef22a0')
const reader=new Marked(createMarkdownExtension(options))
const checked={}
for(const [kind,items] of Object.entries(decks)){
 checked[kind]={}
 for(const {name,seq} of items){
   const refs=seq.map(s=>[reader.lexer(s),reader.parse(s)])
   const stats=checked[kind][name]={}
   for(const key of Object.keys(expected)){
    const {createIncrementalLexer}=await import('./builds/'+key+'.js')
    const stream=createIncrementalLexer(options)
    const parser=new Marked(createIncrementalLexer(options).extension)
    const history=seq.map((s,i)=>{
      const got=stream.update(s)
      assert.deepStrictEqual(got,refs[i][0])
      assert.equal(parser.parse(s),refs[i][1])
      return got
    })
    stats[key]={...stream.stats}
    stream.reset()
    for(const [i,result] of history.entries())assert.deepStrictEqual(result,refs[i][0])
   }
 }
}
fs.writeFileSync('out/parity.json',JSON.stringify(checked))
// Separate unmeasured copy. No counters or hook installation in the timed processes.
const probes=[]
globalThis.probes=probes
function inject(s,from,to){
 assert.equal(s.split(from).length,2)
 return s.replace(from,to)
}
let probe=inject(source('p0'),'function flatTags(grammar, src, live) {',`
function flatTags(grammar, src, live) {
 const result=tryJob(grammar,src,live)
 globalThis.probes.push([src.length,!!result])
 return result
}
function tryJob(grammar,src,live){`)
probe=inject(probe,'function lex(text) {','function lex(text) { globalThis.units.push(text.length);')
fs.writeFileSync('builds/diagnose.js',probe)
const {createIncrementalLexer}=await import('./builds/diagnose.js')
const paths={}
for (const {name,seq} of decks.web){
 const s=createIncrementalLexer(options)
 paths[name]=seq.map((text,i)=>{
   globalThis.units=[]
   const value=s.update(text)
   assert.deepStrictEqual(value,reader.lexer(text))
   return {i,len:text.length,op:text===seq[i-1]?'same':!i||text.startsWith(seq[i-1])?'append':'edit',probes:probes.splice(0),blocks:globalThis.units}
 })
}
fs.writeFileSync('out/paths.json',JSON.stringify(paths))
