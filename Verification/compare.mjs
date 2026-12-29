// Feed the same synthetic trees to two independent implementations.
import assert from 'node:assert/strict'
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

const requests = Array.from({ length: 400 }, () => {
  const request = { version: 1, expr: tree(1 + random(4)) }
  if (random(3)) request.round = { scale: random(13), mode: 'halfEven' }
  return request
})
const run = spawnSync('swift', ['run', '--package-path', 'Verification/Consumer', 'Consumer', '--fixtures'], {
  cwd: new URL('../', import.meta.url),
  input: requests.map(t => JSON.stringify(t)).join('\n') + '\n',
  encoding: 'utf8'
})
assert.equal(run.status, 0, run.stderr)
const results = run.stdout.trim().split('\n').map(s => JSON.parse(s))
assert.equal(results.length, requests.length)
requests.forEach((request, i) => {
  assert.deepEqual(results[i], evaluate(request, {}), JSON.stringify(request))
})
console.log('PASS', requests.length, 'generated scalar trees')
