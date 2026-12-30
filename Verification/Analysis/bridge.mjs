// Independent expansion against the existing v1 oracle.
import assert from 'node:assert/strict'
import { evaluate } from '../../Reference/calculator.mjs'

const col = column => ({ref: 'sales@1', column})
const op = (op, ...args) => ({op, args})
const stage = (p, w, q) => op('multiply', op('weightedMean', col(p), col(w)), op('sum', col(q)))
const a = stage('p0','q0','q0'), b = stage('p0','q0','q1')
const c = stage('p0','q1','q1'), d = stage('p1','q1','q1')
const sub = (x, y) => op('subtract', x, y)
const expr = sub(sub(d,a), op('add', op('add', sub(b,a), sub(c,b)), sub(d,c)))
const rows = [
  {id:'standard', q0:'80', q1:'30', p0:'10', p1:'9'},
  {id:'premium', q0:'20', q1:'90', p0:'20', p1:'19'}
]
const table = {columns:{q0:'1', q1:'1', p0:'EUR', p1:'EUR'}, rows}
const run = () => evaluate({version:1, expr}, {'sales@1':table})
const result = run()
assert.deepEqual([result.nodes, result.cells, result.value], [55,48,'0'])
for (let i=2; i<6; i++) rows.push({id:'extra'+i, q0:'1', q1:'1', p0:'1', p1:'1'})
assert.equal(run().error, 'cellBudget')
console.log('PASS 55 nodes, 48 reads, residual 0. Six rows exceed the v1 budget.')
