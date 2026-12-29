// Feed the same synthetic trees to two independent implementations.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { spawnSync } from 'node:child_process'
import { evaluate } from '../Reference/calculator.mjs'

let state = 10576
function random(bound) {
  state = (Math.imul(state, 1664525) + 1013904223) >>> 0
  return (state >>> 5) % bound
}

const digits = n => Array.from({ length: n }, () => random(10)).join('')
const operations = ['add', 'subtract', 'multiply', 'divide']
function tree(depth) {
  if (depth && random(5)) {
    const op = operations[random(operations.length)]
    return { op, args: [tree(depth - 1), tree(depth - 1)] }
  }
  const sign = random(2) ? '-' : ''
  const integer = random(6) ? String(1 + random(9)) + digits(random(24)) : '0'
  const fraction = random(3) ? '.' + digits(1 + random(14)) : ''
  return { decimal: sign + integer + fraction }
}

const scalarRequests = Array.from({ length: 400 }, () => {
  const request = { version: 1, expr: tree(1 + random(4)) }
  if (random(3)) request.round = { scale: random(13), mode: 'halfEven' }
  return request
})
const read = name => JSON.parse(readFileSync(new URL(`../Reference/fixtures/${name}.json`, import.meta.url)))
const data = read('data')
const corpus = [...read('examples'), ...read('tests')]
const requests = [...corpus.map(t => t.request), ...scalarRequests]

// Exercise exact intermediate values and composition with the scalar path.
const vector = values => ({ vector: values.map(String) })
const decimal = value => ({ decimal: String(value) })
const call = (op, ...args) => ({ op, args })
const price = { ref: 'orders@3', column: 'price' }
const weight = { ref: 'orders@3', column: 'weight' }
const rate = { ref: 'rates@1', column: 'currentBP', row: 'A' }
for (const expr of [
  call('add', call('sum', price), { ...price, row: 'A' }),
  call('weightedMean', price, vector([1, 1])),
  call('weightedMean', price, price),
  call('weightedMean', weight, weight),
  call('npv', rate, vector([1, 2])),
  call('deltaPP', decimal(10), decimal(5)),
  call('mean', decimal(1)),
  call('sum', call('sum', weight)),
  call('add', vector([1]), decimal(2))
]) requests.push({ version: 1, expr })

for (let i = 0; i < 50; i++) {
  const size = 2 + random(6)
  const values = vector(Array.from({ length: size }, () => random(2001) - 1000))
  const weights = vector(Array.from({ length: size }, () => random(5)))
  const fractionalRate = decimal(['-1', '-0.5', '0', '0.01', '0.125', '1'][random(6)])
  for (const expr of [
    call('npv', fractionalRate, values),
    call('add', call('mean', values), call('sum', values)),
    call('multiply', call('weightedMean', values, weights), decimal(3))
  ]) {
    const request = { version: 1, expr }
    if (random(3)) request.round = { scale: random(13), mode: 'halfEven' }
    requests.push(request)
  }
}

for (const value of ['0.1', '0.23456789012345', '999999999999999999999999.99999999999999']) {
  requests.push({
    version: 1,
    expr: call('npv', decimal(value), vector(Array(64).fill(1))),
    round: { scale: 2, mode: 'halfEven' }
  })
}

const run = spawnSync('swift', ['run', '--package-path', 'Verification/Consumer', 'Consumer', '--fixtures'], {
  cwd: new URL('../', import.meta.url),
  input: requests.map(t => JSON.stringify(t)).join('\n') + '\n',
  encoding: 'utf8'
})
assert.equal(run.status, 0, run.stderr)
const results = run.stdout.trim().split('\n').map(s => JSON.parse(s))
assert.equal(results.length, requests.length)
// Swift rejects malformed trees before execution. Pin each differing oracle
// count, and require every remaining field (including cells) to match.
const preflightNodes = new Map([[26, 1], [27, 1], [28, 1], [29, 1], [30, 2], [32, 20], [33, 2]])
requests.forEach((request, i) => {
  const expected = evaluate(request, data)
  if (preflightNodes.has(i + 1)) {
    assert.equal(expected.nodes, preflightNodes.get(i + 1))
    assert.equal(expected.ok, false)
    assert.deepEqual(results[i], { ...expected, nodes: 0 })
  } else {
    assert.deepEqual(results[i], expected, JSON.stringify(request))
  }
})
console.log('PASS', corpus.length, 'corpus cases and', requests.length - corpus.length, 'additional trees')
