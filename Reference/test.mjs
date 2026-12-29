import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'
import { evaluate } from './calculator.mjs'
const read = f=>JSON.parse(readFileSync(new URL('./fixtures/'+f+'.json',import.meta.url),'utf8'))
const data=read('data')
const tests=[...read('examples'),...read('tests')]
for(const [i,t] of tests.entries()){
  const result=evaluate(t.request,data)
  for(const [k,v] of Object.entries(t.expect))assert.deepEqual(result[k],v,'Case '+(i+1)+' · '+k+' / '+JSON.stringify(result))
}
assert.deepEqual(evaluate(tests[0].request,data).inputs,['rates@1/A/currentBP','rates@1/A/previousBP'])
assert.deepEqual(evaluate(tests[2].request,data).inputs.length,4)
console.log('PASS', tests.length,'cases and 2 lineage checks')
