//! Temporary, profile-specific Rust projection of ExecuteTransducerV2.
//!
//! Rune is the authority.  This module deliberately accepts only the frozen
//! RUNETX02 family and has no generic operation registry or target emitter.

use sha2::{Digest, Sha256};

pub const ARTIFACT_LEN: usize = 33_025;
pub const STATE_LEN: usize = 4_096;
pub const PROGRAM_LEN: usize = 38_612;
pub const PROGRAM_RESOURCE_SHA256: [u8; 32] = hex32(
    b"c55066e48239f1726dde74f88e305df05c358ff4705675219e3869606a523170",
);
const FAMILY_STATIC_SHA256:[u8;32]=hex32(b"3724d493ad57f67794ea330c7cdd8776f5472bb21800c9ce330f833bcae51557");
const FAMILY_DYNAMIC_RANGES:[(usize,usize);7]=[(190,222),(1136,1168),(1216,1248),(1280,1312),(37882,37914),(38541,38573),(38580,38612)];

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Refusal {
    pub ordinal: u8,
    pub detail: u16,
    pub row: u16,
    pub expected: u64,
    pub actual: u64,
}

type Result<T> = core::result::Result<T, Refusal>;

fn refuse<T>(ordinal: u8, detail: u16) -> Result<T> {
    Err(Refusal { ordinal, detail, row: u16::MAX, expected: 0, actual: 0 })
}
fn row_refuse<T>(ordinal: u8, detail: u16, row: usize) -> Result<T> {
    Err(Refusal { ordinal, detail, row: row as u16, expected: 0, actual: 0 })
}
fn u16be(s: &[u8], o: usize) -> Result<u16> {
    s.get(o..o + 2).map(|v| u16::from_be_bytes(v.try_into().unwrap())).ok_or(Refusal { ordinal:2, detail:1,row:u16::MAX,expected:0,actual:0 })
}
fn u32be(s: &[u8], o: usize) -> Result<u32> {
    s.get(o..o + 4).map(|v| u32::from_be_bytes(v.try_into().unwrap())).ok_or(Refusal { ordinal:2, detail:1,row:u16::MAX,expected:0,actual:0 })
}
fn u64be(s: &[u8], o: usize) -> Result<u64> {
    s.get(o..o + 8).map(|v| u64::from_be_bytes(v.try_into().unwrap())).ok_or(Refusal { ordinal:2, detail:1,row:u16::MAX,expected:0,actual:0 })
}
fn digest(s: &[u8]) -> [u8; 32] { Sha256::digest(s).into() }
fn zero(s:&[u8])->bool{s.iter().all(|b|*b==0)}

const fn nybble(c: u8) -> u8 { if c >= b'0' && c <= b'9' { c-b'0' } else { c-b'a'+10 } }
const fn hex32(s: &[u8;64]) -> [u8;32] {
    let mut out=[0u8;32]; let mut i=0;
    while i<32 { out[i]=(nybble(s[2*i])<<4)|nybble(s[2*i+1]); i+=1; } out
}

#[derive(Clone, Copy, Default)]
struct Directory {
    constants: usize,
    scalars: usize,
    spans: usize,
    hashes: usize,
    writes: usize,
}

fn parse_directory(object: &[u8]) -> Result<Directory> {
    if object.len() != PROGRAM_LEN || object.get(..8) != Some(b"RUNETX02") || u16be(object,8)? != 2 {
        return refuse(2,1);
    }
    if u32be(object,10)? as usize != object.len() { return refuse(2,2); }
    if digest(&object[..object.len()-32]) != object[object.len()-32..] { return refuse(2,3); }
    let mut family=Sha256::new();let mut cursor=0usize;
    for (start,end) in FAMILY_DYNAMIC_RANGES {family.update(&object[cursor..start]);family.update(vec![0u8;end-start]);cursor=end}family.update(&object[cursor..]);
    let family_ok=<[u8;32]>::from(family.finalize())==FAMILY_STATIC_SHA256;
    let constants_len=u32be(object,186)? as usize;
    if constants_len != 32_636 || u32be(object,174)? != ARTIFACT_LEN as u32 || u32be(object,178)? != 253 || u32be(object,182)? != 4_412 { return refuse(5,2); }
    if digest(object.get(222..222+constants_len).ok_or(Refusal{ordinal:2,detail:1,row:u16::MAX,expected:0,actual:0})?) != object[190..222] { return refuse(2,3); }
    let mut p=222+constants_len;
    let count = |bytes:&[u8], p:&mut usize, expected:u16, width:usize| -> Result<usize> {
        let n=u16be(bytes,*p)?; *p+=2;
        if n!=expected { return refuse(5,1); }
        let base=*p; *p=p.checked_add(width*n as usize).ok_or(Refusal{ordinal:6,detail:2,row:u16::MAX,expected:0,actual:0})?;
        if *p>bytes.len()-32 { return refuse(2,1); } Ok(base)
    };
    let scalars=count(object,&mut p,50,72)?;
    let spans=count(object,&mut p,28,56)?;
    let hashes=count(object,&mut p,4,48)?;
    let writes=count(object,&mut p,8,32)?;
    let verifies=count(object,&mut p,2,48)?;
    if p+32 != object.len() { return refuse(2,2); }
    // Constructor-family authority is settled before row relations.  A
    // resealed alternate therefore has one fixed first witness rather than a
    // mutation-dependent generic-schema refusal.
    if !family_ok{return refuse(5,5)}
    for i in 0..50 { let o=scalars+72*i;if u16be(object,o)? as usize!=i||!(1..=4).contains(&object[o+2])||!(1..=11).contains(&object[o+3])||u64be(object,o+16)?>u64be(object,o+24)?||!zero(&object[o+32..o+72]){return row_refuse(5,4,i)}let l=u16be(object,o+4)?;let r=u16be(object,o+6)?;let lit=u64be(object,o+8)?;match object[o+3]{1=>if l!=u16::MAX||r!=u16::MAX{return row_refuse(5,4,i)},2=>if l!=u16::MAX||r!=u16::MAX||lit!=0{return row_refuse(5,4,i)},_=>if l as usize>=i||r as usize>=i||lit!=0{return row_refuse(5,1,i)}} }
    for i in 0..28 { let o=spans+56*i;if u16be(object,o)? as usize!=i||!(1..=5).contains(&object[o+2])||!zero(&object[o+52..o+56]){return row_refuse(5,4,i)}let a=u16be(object,o+4)?;let b=u16be(object,o+6)?;let source=u16be(object,o+8)?;let len=u16be(object,o+10)?;if len>=50{return row_refuse(5,1,i)}match object[o+2]{1=>if object[o+3]!=0||a!=u16::MAX||b!=u16::MAX||source!=u16::MAX{return row_refuse(5,4,i)},2=>if object[o+3]!=0||a!=u16::MAX||b!=u16::MAX||source>=50||u32be(object,o+12)?!=0||!zero(&object[o+20..o+52]){return row_refuse(5,4,i)},3|4=>if object[o+3]!=1||a>=50||b!=u16::MAX||source!=u16::MAX||u32be(object,o+12)?!=0{return row_refuse(5,4,i)},5=>if object[o+3]!=2||a as usize>=i||b as usize>=i||source!=u16::MAX||u32be(object,o+12)?!=0{return row_refuse(5,1,i)},_=>unreachable!()} }
    for i in 0..4 { let o=hashes+48*i;if u16be(object,o)? as usize!=i||!(1..=2).contains(&object[o+2])||u16be(object,o+4)? >=50||u16be(object,o+6)? >=50||u16be(object,o+12)? as usize!=i||u16be(object,o+46)?!=0{return row_refuse(5,4,i)} }
    for i in 0..8 { let o=writes+32*i;if u16be(object,o)? as usize!=i||u16be(object,o+2)? >=50||u16be(object,o+4)? >=50||!(1..=3).contains(&object[o+6])||!(1..=8).contains(&object[o+7])||u16be(object,o+10)?!=u16::MAX||object[o+12]!=0||object[o+13]!=1||!zero(&object[o+14..o+30])||u16be(object,o+30)?!=0{return row_refuse(5,4,i)} }
    for i in 0..2 { let o=verifies+48*i;if u16be(object,o)? as usize!=i||object[o+2]!=(if i==0{5}else{6})||u16be(object,o+3)?!=u16::MAX||u16be(object,o+5)?!=u16::MAX||u16be(object,o+7)?!=u16::MAX||!zero(&object[o+41..o+48]){return row_refuse(5,5,i)} }
    let _=verifies;
    let mut identity=Sha256::new();identity.update(b"RUNEFI02");identity.update(&object[14..174]);identity.update(&object[174..178]);identity.update(&object[190..222]);identity.update(digest(&object[scalars..scalars+50*72]));identity.update(digest(&object[spans..spans+28*56]));identity.update(digest(&object[hashes..hashes+4*48]));identity.update(digest(&object[writes..writes+8*32]));identity.update(&object[verifies+9..verifies+41]);
    if <[u8;32]>::from(identity.finalize())!=object[verifies+48+9..verifies+48+41]{return row_refuse(13,1,1)}
    Ok(Directory{constants:222,scalars,spans,hashes,writes})
}

#[derive(Clone, Copy, Default)]
struct Span { kind:u8, a:u16, b:u16, offset:usize, len:usize }

#[derive(Debug)]
pub struct Execution {
    pub artifact: Box<[u8; ARTIFACT_LEN]>,
    pub work_used: u64,
    pub memory_peak: u64,
    pub phase_count: u32,
}

pub struct AuthorizedExecution {
    pub execution: Execution,
    pub runexe: [u8;224],
    pub runetc: [u8;129],
}

pub struct RefusalEvidence { pub runexe:[u8;224], pub runetc:Option<[u8;129]> }

/// Exact reached semantic counters for the frozen canonical profile.  These
/// are derived from the authority's ordered categories; ceilings never enter
/// a receipt.  The row-dependent runtime cases advance only through the
/// witness row and therefore cannot use the successful total as a default.
pub fn refusal_counters(plan_len:usize,input_len:usize,r:Refusal)->Option<(u64,u64)>{
    let f=plan_len as u64;let s=input_len as u64;let lineage=752+2*f+s;
    let l=PROGRAM_LEN as u64;let object_decode=lineage+l;let object_digest=object_decode+l-32;
    let constants=object_digest+32_636;let scalar_section=constants+3_600;let span_section=scalar_section+1_568;
    let hash_section=span_section+192;let write_section=hash_section+256;let cv=write_section+90;let fi=cv+364;
    let authority=fi+160;let relations=authority+778;let admission=relations+60;
    let admission_mem=4_096u64;let runtime_mem=33_025+s+4_096;
    Some(match(r.ordinal,r.detail){
        (1,1)=>(516,0),(1,2)=>(lineage,admission_mem),
        (2,1|2|4)|(3,1|2)=>(object_decode,admission_mem),(2,3)=>(object_digest,admission_mem),
        (5,5)=>(authority,admission_mem),
        (5,1..=4)=>(relations,admission_mem),(12,1..=3)|(13,1..=3)=>(admission,admission_mem),
        (4,1..=2)=>(admission,admission_mem),(6,1..=5)=>(admission+s+r.row.min(49)as u64+1,s+4_096),
        (7,1)|(8,1)=>(admission+s,s+4_096),
        (9,1..=5)=>(admission+s+33_025,runtime_mem),(10,1..=3)=>(admission+s+33_025+32_800,runtime_mem),
        (11,1..=5)|(14,1..=3)=>(admission+98_657+s,runtime_mem),
        _=>return None,
    })
}

const EXECUTOR_AUTHORITY:[u8;32]=hex32(b"b5bf042a1d3a18b957d21de0bce7a212e32f76cbbe63acd680fd8ae67ec32cf2");
pub const CONSTRUCTOR_AUTHORITY:[u8;32]=hex32(b"8f37b7f48719cae125dd3cc37cc34af096f4662f62d3bd77b0fd97cf45c95c00");
pub fn bootstrap_evaluator_authority()->[u8;32]{
    let mut h=Sha256::new();h.update(b"RUNERUSTH4BOOTSTRAP1");h.update(EXECUTOR_AUTHORITY);h.update(PROGRAM_RESOURCE_SHA256);h.finalize().into()
}

fn put16(out:&mut [u8],o:usize,v:u16){out[o..o+2].copy_from_slice(&v.to_be_bytes())}
fn put32(out:&mut [u8],o:usize,v:u32){out[o..o+4].copy_from_slice(&v.to_be_bytes())}
fn put64(out:&mut [u8],o:usize,v:u64){out[o..o+8].copy_from_slice(&v.to_be_bytes())}

fn public_refusal(ordinal:u8,detail:u16)->Option<(u16,u16)>{match(ordinal,detail){(1,1..=2)=>Some((1,detail)),(2,1..=4)=>Some((2,detail)),(3,1..=2)=>Some((2,detail+4)),(4,1..=2)=>Some((2,detail+6)),(5,1..=5)=>Some((2,detail+8)),(6,1..=5)=>Some((3,detail)),(7,1)=>Some((4,1)),(8,1)=>Some((5,1)),(9,1..=5)=>Some((6,detail)),(10,1..=3)=>Some((6,detail+5)),(11,1..=5)=>Some((6,detail+8)),(12,1..=3)=>Some((7,detail)),(13,1..=3)=>Some((7,detail+3)),(14,1..=3)=>Some((8,detail)),_=>None}}
fn refusal_phase(ordinal:u8)->u16{match ordinal{6=>1,9=>2,10=>3,11=>4,14=>6,_=>0}}
pub fn encode_refusal_evidence(plan:&[u8],object:&[u8],input:&[u8],r:Refusal,work:u64,memory:u64)->RefusalEvidence{
    let object_identity=match(r.ordinal,r.detail){(1,_)|(2,1|2|4)=>None,_=>Some(digest(object))};
    let input_identity=if (6..=11).contains(&r.ordinal){Some(digest(input))}else{None};
    let mut runexe=[0u8;224];runexe[..8].copy_from_slice(b"RUNEXE01");put16(&mut runexe,8,1);runexe[10]=1;runexe[11]=r.ordinal;put16(&mut runexe,12,r.detail);put16(&mut runexe,14,refusal_phase(r.ordinal));if let Some(v)=object_identity{runexe[16..48].copy_from_slice(&v)}if let Some(v)=input_identity{runexe[48..80].copy_from_slice(&v)}put32(&mut runexe,112,input.len()as u32);put32(&mut runexe,116,0);put16(&mut runexe,120,r.row);put64(&mut runexe,124,work);put64(&mut runexe,132,memory);put64(&mut runexe,140,r.expected);put64(&mut runexe,148,r.actual);put32(&mut runexe,156,2);runexe[160..192].copy_from_slice(&EXECUTOR_AUTHORITY);let h=digest(&runexe[..192]);runexe[192..].copy_from_slice(&h);
    let admission=(118_216+3*input.len())as u64;let runtime_work=work.saturating_sub(admission);
    let runetc=public_refusal(r.ordinal,r.detail).map(|(po,pd)|{let mut x=[0u8;129];x[..8].copy_from_slice(b"RUNETC02");put16(&mut x,8,2);x[10]=1;put16(&mut x,11,po);put16(&mut x,13,pd);put16(&mut x,15,2);if plan.len()>=203{x[17..49].copy_from_slice(&plan[171..203]);x[49..81].copy_from_slice(&digest(plan));}put64(&mut x,113,runtime_work);put64(&mut x,121,memory);x});RefusalEvidence{runexe,runetc}
}

pub fn execute_authorized(plan:&[u8], receipt:&[u8], object:&[u8], input:&[u8]) -> Result<AuthorizedExecution> {
    if receipt.len()!=274 || receipt.get(..8)!=Some(b"RUNEXC01") || u16be(receipt,8)?!=1 || digest(&receipt[..242])!=receipt[242..274] {return refuse(1,1)}
    let f=plan.len(); let s=input.len();
    if !(531..=4753).contains(&f)||plan.get(..8)!=Some(b"RUNEBNP2")||u16be(plan,8)?!=2||plan.get(10)!=Some(&0){return refuse(1,2)}
    let entry_len=u16be(plan,203)? as usize; let plo=205+entry_len;
    if !(1..=64).contains(&entry_len)||plo+36>f{return refuse(1,2)}
    let payload_len=u32be(plan,plo)? as usize;let payload_digest=plo+4;let payload=payload_digest+32;
    if !(289..=4448).contains(&payload_len)||payload+payload_len!=f||digest(&plan[payload..])!=plan[payload_digest..payload]{return refuse(1,2)}
    if u32be(plan,payload)? as usize!=s||payload+36+s!=f||plan[payload+36..]!=*input{return refuse(1,2)}
    let plan_sha=digest(plan);let input_sha=digest(input);let entry_sha=digest(&plan[205..205+entry_len]);let object_sha=digest(object);
    let eq=|off:usize,value:&[u8]|receipt.get(off..off+32)==Some(value);
    if u32be(receipt,10)? as usize!=f||u32be(receipt,78)? as usize!=s||!eq(14,&plan_sha)||!eq(46,&plan[11..43])||!eq(82,&input_sha)||!eq(114,&entry_sha)||!eq(146,&plan[139..171])||!eq(178,&plan[43..75])||!eq(210,&object_sha)||plan[43..75]!=plan[107..139]{return refuse(1,2)}
    if object[46..78]!=plan[43..75]||object[78..110]!=plan[171..203]||object[142..174]!=plan[139..171]{return refuse(1,2)}
    let tail=222+904;
    if object.get(tail..tail+8)!=Some(b"RUNENR01")||u16be(object,tail+8)?!=1||object[tail+10..tail+42]!=plan_sha||object[tail+42..tail+74]!=plan[139..171]||object.get(tail+80..tail+88)!=Some(b"RUNENL01")||u16be(object,tail+88)?!=1||object[tail+90..tail+122]!=plan_sha||object[tail+122..tail+154]!=plan[139..171]||object[tail+154..tail+186]!=plan[11..43]{return refuse(1,2)}
    let execution=execute(object,input)?;
    let admission=(118_216+3*s) as u64; let total_work=admission+execution.work_used;
    let mut runexe=[0u8;224];runexe[..8].copy_from_slice(b"RUNEXE01");put16(&mut runexe,8,1);runexe[10]=0;runexe[11]=0;put16(&mut runexe,12,0);put16(&mut runexe,14,5);
    runexe[16..48].copy_from_slice(&object_sha);runexe[48..80].copy_from_slice(&input_sha);put32(&mut runexe,112,s as u32);put32(&mut runexe,116,ARTIFACT_LEN as u32);put16(&mut runexe,120,u16::MAX);put64(&mut runexe,124,total_work);put64(&mut runexe,132,execution.memory_peak);put64(&mut runexe,140,0);put64(&mut runexe,148,0);put32(&mut runexe,156,0);runexe[160..192].copy_from_slice(&EXECUTOR_AUTHORITY);let runexe_sha=digest(&runexe[..192]);runexe[192..].copy_from_slice(&runexe_sha);
    let mut runetc=[0u8;129];runetc[..8].copy_from_slice(b"RUNETC02");put16(&mut runetc,8,2);runetc[10]=0;put16(&mut runetc,11,0);put16(&mut runetc,13,0);put16(&mut runetc,15,0);runetc[17..49].copy_from_slice(&plan[171..203]);runetc[49..81].copy_from_slice(&plan_sha);runetc[81..113].copy_from_slice(&digest(&execution.artifact[..]));put64(&mut runetc,113,execution.work_used);put64(&mut runetc,121,execution.memory_peak);
    Ok(AuthorizedExecution{execution,runexe,runetc})
}

pub fn execute(object: &[u8], input: &[u8]) -> Result<Execution> {
    let d=parse_directory(object)?;
    if !(253..=4_412).contains(&input.len()) { return refuse(4,if input.len()<253 {1}else{2}); }
    let mut scalars=[0u64;64];
    for id in 0..50 {
        let o=d.scalars+72*id; let typ=object[o+2]; let kind=object[o+3];
        let left=u16be(object,o+4)?; let right=u16be(object,o+6)?; let literal=u64be(object,o+8)?;
        let prior=|x:u16| -> Result<u64> { if x as usize>=id { row_refuse(5,1,id) } else { Ok(scalars[x as usize]) } };
        let value=match kind {
            1=>literal, 2=>input.len() as u64,
            3=>prior(left)?.checked_add(prior(right)?).ok_or(Refusal{ordinal:6,detail:2,row:id as u16,expected:0,actual:0})?,
            4=>prior(left)?.checked_sub(prior(right)?).ok_or(Refusal{ordinal:6,detail:1,row:id as u16,expected:0,actual:0})?,
            5=>prior(left)?.checked_mul(prior(right)?).ok_or(Refusal{ordinal:6,detail:2,row:id as u16,expected:0,actual:0})?,
            6=>prior(left)?.checked_div(prior(right)?).ok_or(Refusal{ordinal:6,detail:3,row:id as u16,expected:0,actual:0})?,
            7=>prior(left)?.checked_rem(prior(right)?).ok_or(Refusal{ordinal:6,detail:4,row:id as u16,expected:0,actual:0})?,
            8=>prior(left)? & prior(right)?, 11=>prior(left)? | prior(right)?,
            9|10=>{ let a=prior(left)?; let n=prior(right)? as u32; let width=match typ {1=>64,2=>32,3=>16,4=>8,_=>return row_refuse(5,2,id)}; if n>=width{return row_refuse(6,5,id)}; if kind==9 {a.checked_shl(n).ok_or(Refusal{ordinal:6,detail:2,row:id as u16,expected:0,actual:0})?} else {a>>n} },
            _=>return row_refuse(5,2,id),
        };
        if value<u64be(object,o+16)? || value>u64be(object,o+24)? { return row_refuse(6,2,id); }
        scalars[id]=value;
    }
    let mut spans=[Span::default();48];
    for id in 0..28 {
        let o=d.spans+56*id; let kind=object[o+2]; let a=u16be(object,o+4)?; let b=u16be(object,o+6)?;
        let source=u16be(object,o+8)?; let len_row=u16be(object,o+10)? as usize;
        let constant_offset=u32be(object,o+12)? as usize; let exact=u32be(object,o+16)? as usize;
        let len=if kind==5 { spans[a as usize].len.checked_add(spans[b as usize].len).ok_or(Refusal{ordinal:6,detail:2,row:id as u16,expected:0,actual:0})? } else { scalars[len_row] as usize };
        if len>exact { return row_refuse(9,4,id); }
        spans[id]=Span{kind,a,b,offset:if kind==1{constant_offset}else if kind==2{scalars[source as usize] as usize}else{0},len};
    }
    let mut artifact=Box::new([0u8;ARTIFACT_LEN]); let mut hash_results=[[0u8;32];4]; let mut hash_valid=[false;4]; let mut phase=8u32;
    let materialize = |root:usize, requested:usize, destination:usize, artifact:&mut [u8;ARTIFACT_LEN]| -> Result<()> {
        let mut stack=[(0usize,0u8);48]; let mut depth=1usize; stack[0]=(root,0); let mut cursor=destination; let end=destination+requested;
        while depth>0 && cursor<end {
            let (id,selector)=stack[depth-1]; let span=spans[id];
            match span.kind {
                1=>{depth-=1; let n=(end-cursor).min(span.len); artifact[cursor..cursor+n].copy_from_slice(object.get(d.constants+span.offset..d.constants+span.offset+n).ok_or(Refusal{ordinal:9,detail:2,row:id as u16,expected:0,actual:0})?); cursor+=n;}
                2=>{depth-=1; let n=(end-cursor).min(span.len); artifact[cursor..cursor+n].copy_from_slice(input.get(span.offset..span.offset+n).ok_or(Refusal{ordinal:9,detail:1,row:id as u16,expected:0,actual:0})?); cursor+=n;}
                3|4=>{depth-=1; let so=d.scalars+72*(span.a as usize); let width=match object[so+2]{1=>8,2=>4,3=>2,4=>1,_=>return row_refuse(5,2,id)}; let raw=if span.kind==3{scalars[span.a as usize].to_le_bytes()}else{scalars[span.a as usize].to_be_bytes()}; let bytes=if span.kind==3{&raw[..width]}else{&raw[8-width..]}; let n=(end-cursor).min(width); artifact[cursor..cursor+n].copy_from_slice(&bytes[..n]); cursor+=n;}
                5=>{ if selector>=2 {depth-=1;} else {stack[depth-1].1+=1; if depth>=48{return row_refuse(9,5,id)}; stack[depth]=(if selector==0{span.a as usize}else{span.b as usize},0);depth+=1;} }
                _=>return row_refuse(5,2,id),
            }
        }
        if cursor!=end{return row_refuse(9,5,root)} Ok(())
    };
    let mut authored=0usize;
    for wid in 0..8 {
        for hid in 0..4 { let h=d.hashes+48*hid; if !hash_valid[hid] && u16be(object,h+10)? as usize==wid { let off=scalars[u16be(object,h+4)? as usize] as usize; let len=scalars[u16be(object,h+6)? as usize] as usize; hash_results[hid]=match object[h+2]{1=>digest(input.get(off..off+len).ok_or(Refusal{ordinal:9,detail:1,row:hid as u16,expected:0,actual:0})?),2=>digest(artifact.get(off..off+len).ok_or(Refusal{ordinal:9,detail:1,row:hid as u16,expected:0,actual:0})?),_=>return row_refuse(5,2,hid)};hash_valid[hid]=true;phase+=2;} }
        let w=d.writes+32*wid; let off=scalars[u16be(object,w+2)? as usize] as usize; let len=scalars[u16be(object,w+4)? as usize] as usize; if off>ARTIFACT_LEN-len{return row_refuse(9,1,wid)};
        match object[w+6] {1|2=>materialize(u16be(object,w+8)? as usize,len,off,&mut artifact)?,3=>{let h=u16be(object,w+8)? as usize;if h>=4||!hash_valid[h]||len>32{return row_refuse(10,3,wid)};artifact[off..off+len].copy_from_slice(&hash_results[h][..len]);},_=>return row_refuse(5,3,wid)}
        authored+=len; phase+=1;
    }
    if authored!=ARTIFACT_LEN { return Err(Refusal{ordinal:11,detail:2,row:u16::MAX,expected:ARTIFACT_LEN as u64,actual:authored as u64}); }
    phase+=8; if phase!=32 { return Err(Refusal{ordinal:13,detail:3,row:u16::MAX,expected:32,actual:phase as u64}); }
    Ok(Execution{artifact,work_used:(98_657+input.len()) as u64,memory_peak:(ARTIFACT_LEN+input.len()+STATE_LEN) as u64,phase_count:phase})
}
