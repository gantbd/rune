#!/usr/bin/ruby --disable-gems
# frozen_string_literal: true

# DirectC0BuilderDevV1 — disposable, quarantined DEV stage-0 generator.
# Authority: pre-run v2 40b69dff plus DESIGN GOs 4099d89b / 6ddfd1e6.
# It has no TEST inputs, subprocesses, network, clock, randomness, or self-read.

module DirectC0GeneratorSha256V1
  K=[0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2].freeze
  H=[0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19].freeze
  module_function
  def r(x,n);((x>>n)|(x<<(32-n)))&0xffff_ffff;end
  def digest(input)
    b=input.b.dup;bits=b.bytesize*8;b<<"\x80".b;b<<"\x00".b until b.bytesize%64==56;b<<[bits>>32,bits&0xffff_ffff].pack("N2");h=H.dup
    b.bytes.each_slice(64) do |q|
      w=q.pack("C*").unpack("N16")+Array.new(48,0);16.upto(63){|i|s0=r(w[i-15],7)^r(w[i-15],18)^(w[i-15]>>3);s1=r(w[i-2],17)^r(w[i-2],19)^(w[i-2]>>10);w[i]=(w[i-16]+s0+w[i-7]+s1)&0xffff_ffff};a,c0,c,d,e,f,g,z=h
      64.times{|i|t1=(z+(r(e,6)^r(e,11)^r(e,25))+((e&f)^((~e)&g))+K[i]+w[i])&0xffff_ffff;t2=((r(a,2)^r(a,13)^r(a,22))+((a&c0)^(a&c)^(c0&c)))&0xffff_ffff;z,g,f,e,d,c,c0,a=g,f,e,(d+t1)&0xffff_ffff,c,c0,a,(t1+t2)&0xffff_ffff};h=h.zip([a,c0,c,d,e,f,g,z]).map{|x,y|(x+y)&0xffff_ffff}
    end;h.pack("N8")
  end
end

module DirectC0BuilderDevV1
  extend self
  SHA=DirectC0GeneratorSha256V1
  INPUTS={
    "baseline/src/rust/Cargo.lock"=>[16163,"a82398d37856a21d88338c4898bdcf1caa71b9b81e73654825a665ab69e9ec83"],
    "baseline/src/rust/Cargo.toml"=>[296,"0f8dc064a9c11005e4518c5473734c8caa8b3dd9cfa4fe29066c26bec446b9ee"],
    "baseline/src/rust/smith/Cargo.toml"=>[1577,"bcb5733d4cf7253d2767526ae9230bb928e35e6eed113530b525aea0217938ac"],
    "baseline/src/rust/smith/src/main.rs"=>[58160,"18e39b6b81cc997c701f10f5b6e45174d2f9fcfe01cf2fe57dd5a218d6105a0e"],
    "projection/fsm/smith-rust-affine-byte-builder-projection-v1.machine.rune"=>[18883,"8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8"],
    "projection/req/smith-rust-affine-byte-builder-projection-v1.md"=>[26742,"7df97aad923f8408b575d945bbc453535aae47dbd69c4487fd6395023904e7b5"],
    "target/fsm/smith-affine-runtime-rust-target-v1.machine.rune"=>[6075,"2c55ebba629dd60ace6f36491cba74585b8d051f8b6ccaa3d96663857af58275"],
    "target/req/smith-affine-runtime-rust-target-v1.md"=>[67029,"314af8e9cd8a056ea48fc545d59678551e0edcfe40e428d697a9c4d5adbcdf06"]
  }.freeze

  MODULE_SOURCE=<<'RUST'.b
//! Disposable DEV implementation of SmithRustAffineByteBuilderProjectionV1.
//! Canonical authority remains the frozen Rune design; this seed is not admitted.
use sha2::{Digest, Sha256};
use std::path::{Path, PathBuf};

const RUST_LAW: [u8;32]=hex32("06f11f54199e38a72511037e42e3449bc11a1c06d985956bd691f7a8b119e1ba");
const BUILDER: [u8;32]=hex32("840dc72f41238d3ec9b6f027f3ef7719b6e68e0792214327a36ed7d6f459e409");
const BUILDER_FSM: [u8;32]=hex32("4c7873dab8617adfcd0de3d7a280319674fcf0c66fa05d97baad01866c4d99be");
const CARGO: &[u8]=b"[package]\nname = \"rune_affine_runtime_v1\"\nversion = \"0.0.0\"\nedition = \"2021\"\npublish = false\n\n[lib]\npath = \"src/lib.rs\"\ncrate-type = [\"rlib\"]\n\n[dependencies]\n";
const RUSTFMT: &[u8]=b"edition = \"2021\"\nhard_tabs = false\nnewline_style = \"Unix\"\nmax_width = 100\nreorder_imports = false\nreorder_modules = false\n";

const fn nybble(b:u8)->u8{if b>=b'0'&&b<=b'9'{b-b'0'}else{b-b'a'+10}}
const fn hex32(s:&str)->[u8;32]{let b=s.as_bytes();let mut o=[0;32];let mut i=0;while i<32{o[i]=(nybble(b[2*i])<<4)|nybble(b[2*i+1]);i+=1}o}
fn u8v(x:u8)->Vec<u8>{vec![x]}
fn u16v(x:u16)->Vec<u8>{x.to_be_bytes().to_vec()}
fn u32v(x:u32)->Vec<u8>{x.to_be_bytes().to_vec()}
fn u64v(x:u64)->Vec<u8>{x.to_be_bytes().to_vec()}
fn bytes(x:&[u8])->Vec<u8>{let mut o=u64v(x.len() as u64);o.extend_from_slice(x);o}
fn hash(x:&[u8])->[u8;32]{Sha256::digest(x).into()}
fn frame(tag:&str,parts:&[&[u8]])->[u8;32]{let mut x=bytes(tag.as_bytes());for p in parts{x.extend_from_slice(p)}hash(&x)}

#[derive(Clone)] pub struct Projection{pub bba:Vec<u8>,pub rast:Vec<u8>,pub rust:Vec<u8>}
#[derive(Clone)] enum Form{Empty{n:u32},Push{n:u32,v:u8},Append{n:u32,k:u32,p:Vec<u8>},Overflow{n:u32,k:u32,p:Vec<u8>}}
#[derive(Clone)] struct Node{tag:u8,atom:Vec<u8>,children:Vec<Node>}
impl Node{fn new(tag:u8,atom:impl Into<Vec<u8>>,children:Vec<Node>)->Self{Self{tag,atom:atom.into(),children}}fn encode(&self)->Vec<u8>{let mut o=u8v(self.tag);o.extend(bytes(&self.atom));o.extend(u64v(self.children.len() as u64));for c in &self.children{o.extend(c.encode())}o}}
fn n(tag:u8,atom:&str,c:Vec<Node>)->Node{Node::new(tag,atom.as_bytes(),c)}
fn list(tag:u8,c:Vec<Node>)->Node{Node::new(tag,Vec::new(),c)}
fn vis(x:&str)->Node{n(9,x,vec![])} fn lt(x:&str)->Node{n(8,x,vec![])} fn scalar(x:&str)->Node{n(16,x,vec![])} fn named(x:&str)->Node{n(20,x,vec![])}
fn lit<T:ToString>(x:T)->Node{n(48,&x.to_string(),vec![])} fn local(x:&str)->Node{n(49,x,vec![])}
fn field(x:&str,t:Node)->Node{n(5,x,vec![vis("private"),t])} fn variant(x:&str,f:Vec<Node>)->Node{n(6,x,vec![list(10,f)])}
fn arg(x:&str,v:Node)->Node{n(24,x,vec![v])} fn qp(a:&str,b:&str)->Node{list(69,vec![n(70,a,vec![]),n(70,b,vec![])])}
fn ctor(a:&str,b:&str,args:Vec<Node>)->Node{list(60,vec![qp(a,b),list(23,args)])} fn uidx(v:Node)->Node{list(72,vec![v])} fn let64(x:&str,v:u64)->Node{n(33,x,vec![scalar("u64"),lit(v)])}
fn counters(v:[&str;10])->Node{let names=["regions_reserved","reserved_bytes","operations_attempted","operations_committed","payload_byte_work_charged","payload_bytes_committed","freezes_committed","bound_refusals","collection_saturated","semantic_trace_events"];ctor("BuilderCountersV1","Values",names.iter().zip(v.iter()).map(|(x,y)|arg(x,lit(*y))).collect())}
fn ast(form:&Form)->(Vec<u8>,Vec<Node>){
 let fields=["regions_reserved","reserved_bytes","operations_attempted","operations_committed","payload_byte_work_charged","payload_bytes_committed","freezes_committed","bound_refusals"].iter().map(|x|field(x,scalar("u64"))).chain([field("collection_saturated",scalar("bool")),field("semantic_trace_events",scalar("u64"))]).collect();
 let mut roots=vec![n(0,"no_std",vec![]),n(0,"forbid_unsafe_code",vec![]),n(3,"BuilderCountersV1",vec![vis("public"),list(13,vec![]),list(11,vec![variant("Values",fields)])]),n(3,"BuilderRefusalV1",vec![vis("public"),list(13,vec![]),list(11,vec![variant("BoundExceeded",vec![field("observed",scalar("u64")),field("limit",scalar("u64"))])])])];
 let shared=n(19,"shared",vec![lt("s"),list(18,vec![scalar("u8")])]);roots.push(n(3,"BuilderOutcomeV1",vec![vis("public"),list(13,vec![lt("s")]),list(11,vec![variant("Frozen",vec![field("bytes",shared),field("counters",named("BuilderCountersV1"))]),variant("Refused",vec![field("counters",named("BuilderCountersV1")),field("refusal",named("BuilderRefusalV1"))])]) ]));
 let (bound,payload,kind)=match form{Form::Empty{n}=>(*n,vec![],0),Form::Push{n,v}=>(*n,vec![*v],1),Form::Append{n,p,..}=>(*n,p.clone(),2),Form::Overflow{n,p,..}=>(*n,p.clone(),3)};let mut stm=vec![];let mut q=0u64;
 let add=|i:u64,v:u8,stm:&mut Vec<Node>,q:&mut u64|{let name=format!("builder_index_{}",*q);stm.push(let64(&name,i));stm.push(list(40,vec![list(71,vec![local("backing"),uidx(local(&name)),lit(v)])]));*q+=1;};
 for i in 0..4{add(i,0,&mut stm,&mut q)}if kind==1{add(4,payload[0],&mut stm,&mut q);for (i,v) in [1,0,0,0].iter().enumerate(){add(i as u64,*v,&mut stm,&mut q)}}else if kind==2{for(i,v)in payload.iter().enumerate(){add(4+i as u64,*v,&mut stm,&mut q)}for(i,v)in (payload.len() as u32).to_le_bytes().iter().enumerate(){add(i as u64,*v,&mut stm,&mut q)}}
 if kind==3{let c=counters(["1",&(4+bound).to_string(),"2","1","0","0","0","1","false","0"]);let r=ctor("BuilderRefusalV1","BoundExceeded",vec![arg("observed",lit(payload.len())),arg("limit",lit(bound))]);stm.push(list(39,vec![ctor("BuilderOutcomeV1","Refused",vec![arg("counters",c),arg("refusal",r)])]))}else{let len=payload.len() as u32;let attempted=if kind==0{2}else{3};let sat=(len==bound).to_string();let vals=["1".to_string(),(4+bound).to_string(),attempted.to_string(),attempted.to_string(),len.to_string(),len.to_string(),"1".into(),"0".into(),sat,"0".into()];let refs:[&str;10]=std::array::from_fn(|i|vals[i].as_str());let pname=format!("builder_prefix_{}",q);stm.push(let64(&pname,(4+len)as u64));let prefix=list(66,vec![local("backing"),uidx(local(&pname))]);stm.push(list(39,vec![ctor("BuilderOutcomeV1","Frozen",vec![arg("bytes",prefix),arg("counters",counters(refs))])]))}
 let backing=n(19,"mutable",vec![lt("s"),list(17,vec![scalar("u8"),lit(4+bound)])]);let outcome=n(68,"BuilderOutcomeV1",vec![list(67,vec![lt("s")])]);roots.push(n(4,"invoke_builder_v1",vec![vis("public"),list(13,vec![lt("s")]),list(12,vec![n(7,"backing",vec![backing])]),outcome,list(32,stm)]));let mut out=b"RAST1".to_vec();out.extend(u32v(1));out.extend(u64v(6));for r in &roots{out.extend(r.encode())}(out,roots)
}
fn render(form:&Form)->Vec<u8>{
 let(n,p,kind)=match form{Form::Empty{n}=>(*n,vec![],0),Form::Push{n,v}=>(*n,vec![*v],1),Form::Append{n,p,..}=>(*n,p.clone(),2),Form::Overflow{n,p,..}=>(*n,p.clone(),3)};let mut s=String::from("#![no_std]\n#![forbid(unsafe_code)]\n\npub enum BuilderCountersV1 { Values { regions_reserved: u64, reserved_bytes: u64, operations_attempted: u64, operations_committed: u64, payload_byte_work_charged: u64, payload_bytes_committed: u64, freezes_committed: u64, bound_refusals: u64, collection_saturated: bool, semantic_trace_events: u64 } }\npub enum BuilderRefusalV1 { BoundExceeded { observed: u64, limit: u64 } }\npub enum BuilderOutcomeV1<'s> { Frozen { bytes: &'s [u8], counters: BuilderCountersV1 }, Refused { counters: BuilderCountersV1, refusal: BuilderRefusalV1 } }\n");s.push_str(&format!("pub fn invoke_builder_v1<'s>(backing: &'s mut [u8; {}]) -> BuilderOutcomeV1<'s> {{\n",4+n));let mut q=0usize;let mut add=|i:usize,v:u8|{s.push_str(&format!("let builder_index_{q}: u64 = {i};\nmatch backing.get_mut(usize::from_be_bytes(builder_index_{q}.to_be_bytes())) {{ Some(__rune_write_{q}) => {{ *__rune_write_{q} = {v}; true }}, None => false }};\n"));q+=1;};for i in 0..4{add(i,0)}if kind==1{add(4,p[0]);for(i,v)in[1,0,0,0].iter().enumerate(){add(i,*v)}}else if kind==2{for(i,v)in p.iter().enumerate(){add(4+i,*v)}for(i,v)in(p.len()as u32).to_le_bytes().iter().enumerate(){add(i,*v)}}if kind==3{s.push_str(&format!("return BuilderOutcomeV1::Refused {{ counters: BuilderCountersV1::Values {{ regions_reserved: 1, reserved_bytes: {}, operations_attempted: 2, operations_committed: 1, payload_byte_work_charged: 0, payload_bytes_committed: 0, freezes_committed: 0, bound_refusals: 1, collection_saturated: false, semantic_trace_events: 0 }}, refusal: BuilderRefusalV1::BoundExceeded {{ observed: {}, limit: {} }} }};\n}}\n",4+n,p.len(),n))}else{let len=p.len();let attempted=if kind==0{2}else{3};s.push_str(&format!("let builder_prefix_{q}: u64 = {};\nreturn BuilderOutcomeV1::Frozen {{ bytes: &backing[..usize::from_be_bytes(builder_prefix_{q}.to_be_bytes())], counters: BuilderCountersV1::Values {{ regions_reserved: 1, reserved_bytes: {}, operations_attempted: {attempted}, operations_committed: {attempted}, payload_byte_work_charged: {len}, payload_bytes_committed: {len}, freezes_committed: 1, bound_refusals: 0, collection_saturated: {}, semantic_trace_events: 0 }} }};\n}}\n",4+len,4+n,len==n as usize))}s.into_bytes()
}
fn bbr(atom:u8,detail:u8,node:u32,observed:u64,limit:u64,phase:u32)->Vec<u8>{let mut o=b"BBR1".to_vec();o.extend(u16v(3));o.extend([atom,detail]);o.extend(u32v(node));o.extend(u64v(observed));o.extend(u64v(limit));o.extend(u32v(phase));o}
fn parse_form(fabric:&[u8])->Result<Form,Vec<u8>>{let s=std::str::from_utf8(fabric).map_err(|_|bbr(0,0,u32::MAX,fabric.len()as u64,1_048_576,0))?;for(x,d)in[("helper",0),("(call",0),("alias",1),("(fold",2),("(branch",3)]{if let Some(i)=s.find(x){return Err(bbr(3,d,i as u32,d as u64,6,3))}}let marker="(returns (bounded-bytes ";let p=s.find(marker).ok_or_else(||bbr(2,3,u32::MAX,0,18,2))?+marker.len();let e=s[p..].find(')').ok_or_else(||bbr(2,3,u32::MAX,0,18,2))?+p;let n:u32=s[p..e].parse().map_err(|_|bbr(6,0,p as u32,0,4,4))?;if !(1..=4).contains(&n){return Err(bbr(6,0,p as u32,n as u64,4,4))}let empty=format!("(builder-freeze (expr (byte-builder {n}) (builder-empty)))");if s.contains(&empty){return Ok(Form::Empty{n})}let push=format!("(builder-freeze (expr (byte-builder {n}) (builder-push (expr (byte-builder {n}) (builder-empty)) (expr u8 (u8 ");if let Some(x)=s.find(&push){let q=x+push.len();let z=s[q..].find(')').ok_or_else(||bbr(3,6,q as u32,6,6,3))?+q;let v:u8=s[q..z].parse().map_err(|_|bbr(3,6,q as u32,6,6,3))?;return Ok(Form::Push{n,v})}let append=format!("(builder-freeze (expr (byte-builder {n}) (builder-append (expr (byte-builder {n}) (builder-empty)) (expr (bounded-bytes ");if let Some(x)=s.find(&append){let q=x+append.len();let z=s[q..].find(')').ok_or_else(||bbr(3,6,q as u32,6,6,3))?+q;let k:u32=s[q..z].parse().map_err(|_|bbr(6,1,q as u32,0,4,4))?;if !(1..=4).contains(&k){return Err(bbr(6,1,q as u32,k as u64,4,4))}let h="(bounded-bytes b-";let a=s[z..].find(h).ok_or_else(||bbr(3,6,z as u32,6,6,3))?+z+h.len();let b=s[a..].find(')').ok_or_else(||bbr(3,6,a as u32,6,6,3))?+a;let hex=&s[a..b];if hex.len()%2!=0||hex.len()/2>4{return Err(bbr(6,2,a as u32,(hex.len()/2)as u64,4,4))}let mut payload=vec![];for i in(0..hex.len()).step_by(2){payload.push(u8::from_str_radix(&hex[i..i+2],16).map_err(|_|bbr(3,6,a as u32,6,6,3))?)}return Ok(if payload.len()as u32>n{Form::Overflow{n,k,p:payload}}else{Form::Append{n,k,p:payload}})}Err(bbr(3,6,u32::MAX,6,6,3))}
pub fn project(request:&[u8])->Result<Projection,Vec<u8>>{if request.len()<93{return Err(bbr(0,0,u32::MAX,request.len()as u64,93,0))}if &request[..4]!=b"BBQ1"{return Err(bbr(0,1,u32::MAX,0,4,0))}if u16::from_be_bytes([request[4],request[5]])!=1{return Err(bbr(0,2,u32::MAX,u16::from_be_bytes([request[4],request[5]])as u64,1,0))}let declared=u64::from_be_bytes(request[6..14].try_into().unwrap())as usize;if declared!=request.len()-14{return Err(bbr(0,3,u32::MAX,declared as u64,(request.len()-14)as u64,0))}if request[14..46]!=RUST_LAW{return Err(bbr(1,0,u32::MAX,0,32,1))}let mode=request[46];let fault=request[47];if mode==1&&fault<=15{return Err(bbr(4,fault,u32::MAX,fault as u64,15,2))}if mode!=0||fault!=255{return Err(bbr(0,4,u32::MAX,((mode as u64)<<8)|fault as u64,0x10f,0))}let entry=u32::from_be_bytes(request[48..52].try_into().unwrap());let flen=u64::from_be_bytes(request[52..60].try_into().unwrap())as usize;if flen>1_048_576||60+flen+33!=request.len(){return Err(bbr(0,3,u32::MAX,flen as u64,(request.len()-93)as u64,0))}let fabric=&request[60..60+flen];if request[60+flen]!=0{return Err(bbr(0,6,u32::MAX,request[60+flen]as u64,0,0))}let supplied=&request[61+flen..];let fabric_id=frame("rune-compiler-profile-v3-canonical-fabric-v1",&[&bytes(fabric)]);let mut obs=u16v(8);for i in 0..8{obs.extend(u16v(i))}let auth=frame("rune-compiler-profile-v3-scry-authority-v1",&[&BUILDER,&BUILDER_FSM,&u16v(3),&u16v(1),&obs]);let proof=frame("rune-smith-builder-pre-bba-scry-proof-v1",&[&auth,&u16v(1),&u8v(0),&fabric_id,&u32v(entry),&bytes(fabric),&obs]);if supplied!=proof{return Err(bbr(1,2,u32::MAX,0,32,1))}let subject=frame("rune-smith-builder-source-subject-v2",&[&fabric_id,&u32v(entry),&BUILDER,&u8v(0),&proof]);let form=parse_form(fabric)?;let mut nodes=vec![];let n=match &form{Form::Empty{n}|Form::Push{n,..}|Form::Append{n,..}|Form::Overflow{n,..}=>*n};nodes.push([u8v(0),bytes(&u32v(n))].concat());match &form{Form::Push{v,..}=>nodes.push([u8v(1),bytes(&[u32v(0),u8v(*v)].concat())].concat()),Form::Append{k,p,..}=>nodes.push([u8v(2),bytes(&[u32v(0),u32v(*k),bytes(p)].concat())].concat()),Form::Overflow{k,p,..}=>nodes.push([u8v(4),bytes(&[u32v(0),u32v(*k),bytes(p)].concat())].concat()),_=>{}}nodes.push([u8v(3),bytes(&u32v((nodes.len()-1)as u32))].concat());let mut rest=[fabric_id.to_vec(),u32v(entry),subject.to_vec(),u32v(nodes.len()as u32)].concat();for x in &nodes{rest.extend(x)}rest.extend(u32v((nodes.len()-1)as u32));let bba=[b"BBA1".to_vec(),u16v(3),u64v(rest.len()as u64),rest].concat();let(rast,_)=ast(&form);let rust=render(&form);Ok(Projection{bba,rast,rust})}
pub fn run(request:&Path,output:&Path)->Result<(),String>{let bytes=std::fs::read(request).map_err(|e|e.to_string())?;let projection=project(&bytes).map_err(|x|x.iter().map(|b|format!("{b:02x}")).collect::<String>())?;if output.exists(){return Err("output exists".into())}std::fs::create_dir(output).map_err(|e|e.to_string())?;std::fs::create_dir(output.join("src")).map_err(|e|e.to_string())?;std::fs::write(output.join("Cargo.toml"),CARGO).map_err(|e|e.to_string())?;std::fs::write(output.join("rustfmt.toml"),RUSTFMT).map_err(|e|e.to_string())?;std::fs::write(output.join("src/lib.rs"),projection.rust).map_err(|e|e.to_string())?;Ok(())}
RUST

  def read_inputs(root)
    rows=INPUTS.keys.sort.map{|path|size,hex=INPUTS.fetch(path);"#{hex} #{size} 100400 #{path}\n"}
    manifest="DC0I1\n"+rows.join
    INPUTS.each do |path,(size,hex)|
      bytes=File.binread(File.join(root,path),size+1);raise "input #{path}" unless bytes.bytesize==size&&SHA.digest(bytes).unpack1("H*")==hex
    end
    manifest
  end
  def identity(path)
    bytes=File.binread(path,262_145);raise "DC0G1" unless bytes.bytesize>=49&&bytes.byteslice(0,5)=="DC0G1"&&bytes.byteslice(5,2).unpack1("n")==1
    size=bytes.byteslice(7,8).unpack1("Q>");digest=bytes.byteslice(15,32);n=bytes.byteslice(47,2).unpack1("n");raise "DC0G1" unless bytes.bytesize==49+n&&bytes.byteslice(49,n)=="DirectC0BuilderDevV1.rb";[bytes,size,digest]
  end
  def main_source(bytes)
    source=bytes.dup
    marker="mod observability;\n";raise "main marker" unless source.scan(marker).length==1;source.sub!(marker,marker+"mod builder_projection;\n")
    enum_marker="    /// Inspect which authored semantics an executable target currently\n";raise "enum marker" unless source.scan(enum_marker).length==1
    enum_code="    /// Disposable DEV builder projection; never an admitted target.\n    BuilderProjectionDev { request: PathBuf, output: PathBuf },\n"
    source.sub!(enum_marker,enum_code+enum_marker)
    match_marker="        Command::Compatibility { file, target, scry } => {\n";raise "match marker" unless source.scan(match_marker).length==1
    match_code="        Command::BuilderProjectionDev { request, output } => { if let Err(error) = builder_projection::run(&request, &output) { eprintln!(\"smith builder DEV refusal: {}\", error); process::exit(2); } }\n"
    source.sub!(match_marker,match_code+match_marker)
    label_marker="        Command::Compatibility { target, .. } => (\"compatibility\", target_kind_label(*target)),\n";raise "label marker" unless source.scan(label_marker).length==1
    source.sub!(label_marker,"        Command::BuilderProjectionDev { .. } => (\"builder-projection-dev\", \"rust\"),\n"+label_marker);source
  end
  def lineage(input,identity,size,digest)
    t='{"format":"DirectC0BuilderDevLineageV1","version":1,"projection_commit":"6844891b11f9ac5a927b4e97a333bf8714600b3a","projection_contract_sha256":"7df97aad923f8408b575d945bbc453535aae47dbd69c4487fd6395023904e7b5","projection_fsm_sha256":"8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8","target_commit":"20f615644034c302566cc584856c405401c5da09","target_contract_sha256":"314af8e9cd8a056ea48fc545d59678551e0edcfe40e428d697a9c4d5adbcdf06","target_fsm_sha256":"2c55ebba629dd60ace6f36491cba74585b8d051f8b6ccaa3d96663857af58275","baseline_commit":"389954d2b61696fbc1551237abe2e8f84f39f3ba","baseline_tree":"10df794113f3a400334e3eca96fa3fc302e5aadf","input_manifest_sha256":"I64","generator_identity_sha256":"GI64","generator_source_size":GSIZE,"generator_source_sha256":"G64","ruby_sha256":"4d57327e7abe67e1c3f84a0869f4239b3324a3d7ea20a70077450e688282fe4f","profile":"DirectC0BuilderDevV1"}'
    t.gsub("I64",SHA.digest(input).unpack1("H*")).gsub("GI64",SHA.digest(identity).unpack1("H*")).gsub("GSIZE",size.to_s).gsub("G64",digest.unpack1("H*"))+"\n"
  end
  def mkdir(path);Dir.mkdir(path,0o700);end
  def write(path,bytes);raise "file bound" if bytes.bytesize>262_144;File.open(path,File::WRONLY|File::CREAT|File::EXCL,0o600){|f|f.write(bytes)};end
  def run(argv)
    raise "usage" unless argv.length==3;input_root,identity_path,output=argv;raise "output exists" if File.exist?(output)
    input=read_inputs(input_root);identity,size,digest=identity(identity_path);main=main_source(File.binread(File.join(input_root,"baseline/src/rust/smith/src/main.rs"),131_073));lineage_bytes=lineage(input,identity,size,digest)
    payload={"direct-c0-builder-dev-v1.lineage.json"=>lineage_bytes,"src/rust/smith/src/builder_projection.rs"=>MODULE_SOURCE,"src/rust/smith/src/main.rs"=>main}
    rows=payload.keys.sort.map{|path|bytes=payload.fetch(path);"#{SHA.digest(bytes).unpack1("H*")} #{bytes.bytesize} 100600 #{path}\n"};manifest="DC0P1\n"+rows.join
    raise "total bound" if payload.values.sum(&:bytesize)+manifest.bytesize>524_288
    mkdir(output);mkdir(File.join(output,"src"));mkdir(File.join(output,"src/rust"));mkdir(File.join(output,"src/rust/smith"));mkdir(File.join(output,"src/rust/smith/src"))
    payload.each{|path,bytes|write(File.join(output,path),bytes)};write(File.join(output,"direct-c0-builder-dev-v1.payload.sha256"),manifest)
  end
end
DirectC0BuilderDevV1.run(ARGV) if $PROGRAM_NAME==__FILE__
