// Independent arithmetic oracle. Input is already decoded and keys must be unique.
function evaluate(request, datasets) {
  const sources = new Set(), operations = []
  let nodes = 0, cells = 0
  const stop = code => { throw new Error(code) }
  const check = (v,code='invalidRequest') => { if (!v) stop(code) }
  const shape = (x, fields) => x !== null && typeof x === 'object' && !Array.isArray(x)
      && Object.keys(x).length === fields.length && fields.every(k=>Object.hasOwn(x,k))
  const validID = x => typeof x === 'string' && /^[a-zA-Z][a-zA-Z0-9._@-]{0,47}$/.test(x)
  const abs = n => n<0n ? -n : n
  function rational(n,d=1n) {
    check(d!==0n, 'divisionByZero')
    if(d<0n){ n=-n; d=-d }
    check(abs(n).toString().length<=1024 && d.toString().length<=1024,'numericLimit')
    let a=abs(n), b=d
    while (b){const t=a%b; a=b; b=t}
    return {n:n/a,d:d/a}
  }
  function decimal(s) {
    check(typeof s==='string' && /^-?(0|[1-9][0-9]{0,23})([.][0-9]{1,14})?$/.test(s),'invalidDecimal')
    const [a,b='']=s.split('.')
    return rational(BigInt(a+b),10n**BigInt(b.length))
  }
  const add=(a,b)=>rational(a.n*b.d+b.n*a.d,a.d*b.d)
  const sub=(a,b)=>rational(a.n*b.d-b.n*a.d,a.d*b.d)
  const mul=(a,b)=>rational(a.n*b.n,a.d*b.d)
  const div=(a,b)=>rational(a.n*b.d,a.d*b.n)
  const scalar=(value,unit='1')=>({value,unit})
  const read=x=>{ check(!Array.isArray(x.value),'expectedScalar'); return x.value }
  const array=x=>{ check(Array.isArray(x.value) && x.value.length>0,'expectedVector'); return x.value }
  const sum=xs=>xs.reduce(add,rational(0n))
  function consume(n){cells+=n;check(cells<=128,'cellBudget')}
  function walk(x,depth) {
    check(++nodes<=64 && depth<=10,'treeBudget')
    if(shape(x,['decimal'])) return scalar(decimal(x.decimal))
    if(shape(x,['vector'])){
      check(Array.isArray(x.vector) && x.vector.length>=1 && x.vector.length<=64,'vectorSize')
      consume(x.vector.length)
      return scalar(x.vector.map(decimal))
    }
    if(shape(x,['ref','column']) || shape(x,['ref','column','row'])){
      const {ref,column,row}=x
      check(validID(ref)&&validID(column)&&(row===undefined||validID(row)))
      check(Object.hasOwn(datasets,ref),'inputDenied')
      const table=datasets[ref]
      check(Object.hasOwn(table.columns,column),'inputDenied')
      const rows=row===undefined ? table.rows : table.rows.filter(r=>r.id===row)
      check(rows.length>=1 && (row===undefined||rows.length===1),'inputDenied')
      consume(rows.length)
      const values=rows.map(r=>{
        check(Object.hasOwn(r,column) && r[column]!==null,'missingValue')
        sources.add(ref+'/'+r.id+'/'+column)
        return decimal(r[column])
      })
      return scalar(row===undefined?values:values[0],table.columns[column])
    }
    check(shape(x,['op','args'])&&typeof x.op==='string'&&Array.isArray(x.args))
    const {op,args}=x
    const single=['sum','mean'].includes(op)
    check(single||['add','subtract','multiply','divide','deltaPP','weightedMean','npv'].includes(op),'unknownOperation')
    check(args.length===(single?1:2),'arity')
    const [a,b]=args.map(y=>walk(y,depth+1))
    operations.push(op)
    if(single){
      const xs=array(a)
      return scalar(op==='mean'?div(sum(xs),rational(BigInt(xs.length))):sum(xs),a.unit)
    }
    if(op==='weightedMean'){
      const xs=array(a),ws=array(b)
      check(xs.length===ws.length,'lengthMismatch')
      check(b.unit==='1'&&ws.every(w=>w.n>=0n)&&sum(ws).n>0n,'invalidWeights')
      // References must share the same row order. Literal pairs are positional.
      check((args[0].ref??null)===(args[1].ref??null),'alignment')
      return scalar(div(sum(xs.map((v,i)=>mul(v,ws[i]))),sum(ws)),a.unit)
    }
    if(op==='npv'){
      const rate=read(a), flows=array(b), factor=add(rational(1n),rate)
      check(a.unit==='1'&&factor.n>0n,'invalidRate')
      check(flows.length>=2,'cashPeriods')
      if(args[1].ref) check(datasets[args[1].ref].rows.every((r,i)=>r.id==='t'+i),'cashPeriods')
      // Equal periods, t0 included, positive inflows.
      return scalar(flows.reduceRight((pv,x)=>add(x,div(pv,factor)),rational(0n)),b.unit)
    }
    const l=read(a), r=read(b)
    if(op==='multiply'){
      check(a.unit==='1'||b.unit==='1','unitMismatch')
      return scalar(mul(l,r),a.unit==='1'?b.unit:a.unit)
    }
    if(op==='divide'){
      check(b.unit==='1'||a.unit===b.unit,'unitMismatch')
      return scalar(div(l,r),b.unit==='1'?a.unit:'1')
    }
    check(a.unit===b.unit,'unitMismatch')
    if(op==='deltaPP'){
      check(a.unit==='bp','expectedBasisPoints')
      return scalar(div(sub(l,r),rational(100n)),'pp')
    }
    return scalar(op==='add'?add(l,r):sub(l,r),a.unit)
  }
  function display(f,rule){
    let scale=rule?.scale??0
    if(!rule){
      let m=f.d
      while(m%2n===0n){m/=2n; scale++}
      let five=0
      while(m%5n===0n){m/=5n; five++}
      check(m===1n,'roundingRequired')
      scale=Math.max(scale,five)
      check(scale<=96,'outputLimit')
    }
    const num=abs(f.n)*10n**BigInt(scale)
    let whole=num/f.d
    const remainder=num%f.d
    if(2n*remainder>f.d || (2n*remainder===f.d && whole%2n===1n)) whole++
    const raw=whole.toString().padStart(scale+1,'0')
    check(raw.length<=128,'outputLimit')
    const value=(f.n<0n&&whole>0n?'-':'')+(scale?raw.slice(0,-scale)+'.'+raw.slice(-scale):raw)
    return {value,precision:remainder===0n?'exact':'rounded'}
  }
  try{
    check((shape(request,['version','expr'])||shape(request,['version','expr','round']))&&request.version===1)
    if(Object.hasOwn(request,'round')){
      const r=request.round
      check(shape(r,['scale','mode'])&&Number.isInteger(r.scale)&&r.scale>=0&&r.scale<=12&&r.mode==='halfEven','roundingPolicy')
    }
    const result=walk(request.expr,1)
    return {ok:true,...display(read(result),request.round),unit:result.unit,inputs:[...sources],operations,nodes,cells}
  } catch(e) {
    return {ok:false,error:e.message,nodes,cells}
  }
}
export { evaluate }
