//! Temporary Rust H4 process projection. Rune remains the sole semantic
//! authority; this executable is not a self-hosting or quarantine claim.

use sha2::{Digest,Sha256};
use shared::native_evaluator_bootstrap::{bootstrap_evaluator_authority,encode_refusal_evidence,execute_authorized,refusal_counters,CONSTRUCTOR_AUTHORITY,PROGRAM_RESOURCE_SHA256};
use std::fs::File;
use std::os::fd::{FromRawFd,RawFd};
use std::os::unix::fs::FileExt;
use std::mem::ManuallyDrop;

const SEMANTIC_AUTHORITY:[u8;32]=hex32(b"b5bf042a1d3a18b957d21de0bce7a212e32f76cbbe63acd680fd8ae67ec32cf2");
const fn n(c:u8)->u8{if c>=b'0'&&c<=b'9'{c-b'0'}else{c-b'a'+10}}
const fn hex32(s:&[u8;64])->[u8;32]{let mut o=[0;32];let mut i=0;while i<32{o[i]=(n(s[i*2])<<4)|n(s[i*2+1]);i+=1}o}
fn sha(bytes:&[u8])->[u8;32]{Sha256::digest(bytes).into()}
fn u16b(s:&[u8],o:usize)->Option<u16>{Some(u16::from_be_bytes(s.get(o..o+2)?.try_into().ok()?))}
fn u32b(s:&[u8],o:usize)->Option<u32>{Some(u32::from_be_bytes(s.get(o..o+4)?.try_into().ok()?))}
fn p16(s:&mut[u8],o:usize,v:u16){s[o..o+2].copy_from_slice(&v.to_be_bytes())}
fn p32(s:&mut[u8],o:usize,v:u32){s[o..o+4].copy_from_slice(&v.to_be_bytes())}
fn p64(s:&mut[u8],o:usize,v:u64){s[o..o+8].copy_from_slice(&v.to_be_bytes())}

fn fd_token(text:&str)->Option<RawFd>{if text.is_empty()||(text.len()>1&&text.starts_with('0'))||!text.bytes().all(|b|b.is_ascii_digit()){return None}let n:text::ParseFd=text.parse().ok()?;if (3..=1023).contains(&n){Some(n)}else{None}}
mod text{pub type ParseFd=i32;}
fn read_exact_at(file:&File,mut out:&mut[u8],mut off:u64)->std::io::Result<()> {while !out.is_empty(){let n=file.read_at(out,off)?;if n==0{return Err(std::io::ErrorKind::UnexpectedEof.into())}off+=n as u64;out=&mut out[n..];}Ok(())}
fn read_window(file:&File,out:&mut[u8],off:u64)->Result<usize,(u16,usize)>{let mut done=0usize;let mut credits=16u8;while done<out.len(){match file.read_at(&mut out[done..],off+done as u64){Ok(0)=>return Err((4,done)),Ok(n)=>{done+=n;credits=16},Err(e)if e.kind()==std::io::ErrorKind::Interrupted=>{if credits==0{return Err((6,done))}credits-=1},Err(_)=>return Err((4,done))}}Ok(done)}
fn write_exact_at(file:&File,mut input:&[u8],mut off:u64)->std::io::Result<()> {while !input.is_empty(){let n=file.write_at(input,off)?;if n==0{return Err(std::io::ErrorKind::WriteZero.into())}off+=n as u64;input=&input[n..];}Ok(())}

#[derive(Clone,Copy)]
struct Failure { result:u8,ordinal:u8,detail:u16,phase:u16,tuple:[u8;32],program:[u8;32],work:u64,memory:u64,expected:u64,actual:u64,child_len:u32,emit:bool }
enum ProcessOutcome { Success, Refused(Failure), EvidenceUnavailable }
fn failure(ordinal:u8,detail:u16,phase:u16,work:u64)->Failure{Failure{result:1,ordinal,detail,phase,tuple:[0;32],program:[0;32],work,memory:0,expected:0,actual:0,child_len:0,emit:true}}

type Snapshot=[u64;14];
fn snapshot(fd:RawFd)->std::io::Result<Snapshot>{unsafe{let mut st:libc::stat=core::mem::zeroed();if libc::fstat(fd,&mut st)!=0{return Err(std::io::Error::last_os_error())}let flags=libc::fcntl(fd,libc::F_GETFL);if flags<0{return Err(std::io::Error::last_os_error())}let off=libc::lseek(fd,0,libc::SEEK_CUR);if off<0{return Err(std::io::Error::last_os_error())}Ok([st.st_dev as u64,st.st_ino as u64,(st.st_mode&libc::S_IFMT)as u64,(st.st_mode&0o777)as u64,st.st_size as u64,st.st_nlink as u64,(flags&libc::O_ACCMODE)as u64,((flags&libc::O_APPEND)!=0)as u64,((flags&libc::O_NONBLOCK)!=0)as u64,off as u64,st.st_mtime as u64,st.st_mtime_nsec as u64,st.st_ctime as u64,st.st_ctime_nsec as u64])}}
fn snapshot_match(fd:RawFd,expected:&Snapshot,base:u64)->Result<(),Failure>{let got=match snapshot(fd){Ok(v)=>v,Err(_)=>{let mut f=failure(12,5,5,base);f.expected=0;f.actual=u64::MAX;f.memory=4_096;return Err(f)}};for(i,(a,b))in expected.iter().zip(got).enumerate(){if *a!=b{let mut f=failure(12,5,5,base+i as u64+1);f.expected=(i+1)as u64;f.actual=b;f.memory=4_096;return Err(f)}}Ok(())}
fn validate_descriptors(tfd:RawFd,afd:RawFd,efd:RawFd,work:u64)->Result<(Snapshot,usize),Failure> {
    let fds=[0,1,2,tfd,afd,efd];let modes=[libc::O_RDONLY,libc::O_WRONLY,libc::O_WRONLY,libc::O_RDONLY,libc::O_WRONLY,libc::O_WRONLY];
    let mut stats:[libc::stat;6]=unsafe{core::mem::zeroed()};let mut stat_ok=[false;6];let mut flags=[-1i32;6];let mut offsets=[-1i64;6];
    // Acquire all facts exactly once without selecting a semantic witness.
    for i in 0..6 {unsafe{stat_ok[i]=libc::fstat(fds[i],&mut stats[i])==0;flags[i]=libc::fcntl(fds[i],libc::F_GETFL);offsets[i]=libc::lseek(fds[i],0,libc::SEEK_CUR)}}
    let e=5usize;let efd_admitted=stat_ok[e]&&flags[e]>=0&&offsets[e]==0&&(flags[e]&libc::O_ACCMODE)==modes[e]&&(flags[e]&(libc::O_APPEND|libc::O_NONBLOCK))==0&&(stats[e].st_mode&libc::S_IFMT)==libc::S_IFREG&&(stats[e].st_mode&0o777)==0o600&&stats[e].st_nlink==0&&stats[e].st_size==0;
    let mut ids=[(0u64,0u64);6];let mut tuple_size=0usize;
    // Classify the cached facts only in the frozen canonical fd order.
    for i in 0..6 {let st=&stats[i];if !stat_ok[i]{let mut f=failure(3,1,3,work+i as u64);f.emit=false;return Err(f)}if flags[i]<0||(flags[i]&libc::O_ACCMODE)!=modes[i]||(flags[i]&(libc::O_APPEND|libc::O_NONBLOCK))!=0{let mut f=failure(3,4,3,work+i as u64);f.emit=false;return Err(f)}if (st.st_mode&libc::S_IFMT)!=libc::S_IFREG||(st.st_mode&0o777)!=0o600{let mut f=failure(3,3,3,work+i as u64);f.emit=false;return Err(f)}let late=|detail:u16,actual:u64|{let mut f=failure(3,detail,3,work+i as u64);f.emit=efd_admitted&&i!=5;f.actual=actual;f};if st.st_nlink!=0{return Err(late(5,st.st_nlink as u64))}if i==3{if !(39_994..=48_312).contains(&(st.st_size as usize)){return Err(late(6,st.st_size as u64))}tuple_size=st.st_size as usize}else if st.st_size!=0{return Err(late(6,st.st_size as u64))}if offsets[i]!=0{return Err(late(7,offsets[i]as u64))}ids[i]=(st.st_dev as u64,st.st_ino as u64)}
    for i in 0..6 {for j in 0..i {if ids[i]==ids[j]{let mut f=failure(3,2,3,work+8);f.emit=false;return Err(f)}}}
    let st=&stats[3];let snap=[st.st_dev as u64,st.st_ino as u64,(st.st_mode&libc::S_IFMT)as u64,(st.st_mode&0o777)as u64,st.st_size as u64,st.st_nlink as u64,(flags[3]&libc::O_ACCMODE)as u64,((flags[3]&libc::O_APPEND)!=0)as u64,((flags[3]&libc::O_NONBLOCK)!=0)as u64,offsets[3]as u64,st.st_mtime as u64,st.st_mtime_nsec as u64,st.st_ctime as u64,st.st_ctime_nsec as u64];Ok((snap,tuple_size))
}

fn emit_runenx(evidence:&File,f:Failure,e:[u8;32])->bool{
    if !f.emit{return false}let mut r=[0u8;188];r[..8].copy_from_slice(b"RUNENX01");p16(&mut r,8,1);r[10]=f.result;r[11]=f.ordinal;p16(&mut r,12,f.detail);p16(&mut r,14,f.phase);p16(&mut r,16,2);r[18..50].copy_from_slice(&f.tuple);r[50..82].copy_from_slice(&e);r[82..114].copy_from_slice(&f.program);p64(&mut r,114,f.work);p64(&mut r,122,f.memory);p64(&mut r,130,f.expected);p64(&mut r,138,f.actual);p32(&mut r,146,f.child_len);p32(&mut r,150,0);let h=sha(&r[..156]);r[156..].copy_from_slice(&h);write_exact_at(evidence,&r,f.child_len as u64).is_ok()
}

fn run()->ProcessOutcome {
    if std::env::vars_os().next().is_some(){return ProcessOutcome::EvidenceUnavailable}
    let args:Vec<String>=std::env::args().skip(1).collect();
    if args.len()!=7||args[0]!="--execute-transducer-v2-native-v1"||args[1]!="--tuple-fd"||args[3]!="--artifact-fd"||args[5]!="--evidence-fd"{return ProcessOutcome::EvidenceUnavailable}
    let (tfd,afd,efd)=match(fd_token(&args[2]),fd_token(&args[4]),fd_token(&args[6])){(Some(t),Some(a),Some(e))=>(t,a,e),_=>return ProcessOutcome::EvidenceUnavailable};
    if tfd==afd||tfd==efd||afd==efd{return ProcessOutcome::EvidenceUnavailable}
    let tuple=unsafe{File::from_raw_fd(tfd)};let artifact=unsafe{File::from_raw_fd(afd)};let evidence=ManuallyDrop::new(unsafe{File::from_raw_fd(efd)});
    let a=args.iter().map(|x|2+x.len()).sum::<usize>() as u64;
    let(admitted_snapshot,candidate_total)=match validate_descriptors(tfd,afd,efd,a+8){Ok(v)=>v,Err(f)=>return ProcessOutcome::Refused(f)};
    let mut header=[0u8;14];if read_exact_at(&tuple,&mut header,0).is_err(){return ProcessOutcome::Refused(failure(4,4,4,a+14))}
    if &header[..8]!=b"RUNERT01"{return ProcessOutcome::Refused(failure(4,1,4,a+28))}if u16b(&header,8)!=Some(1){return ProcessOutcome::Refused(failure(4,2,4,a+28))}
    let total=match u32b(&header,10){Some(v)=>v as usize,None=>return ProcessOutcome::Refused(failure(4,3,4,a+28))};if total!=candidate_total{return ProcessOutcome::Refused(failure(4,3,4,a+28))}
    let mut bytes=vec![0u8;total];bytes[..14].copy_from_slice(&header);if read_exact_at(&tuple,&mut bytes[14..],14).is_err(){return ProcessOutcome::Refused(failure(4,4,4,a+14+total as u64))}
    let mut trailing=[0u8;1];match tuple.read_at(&mut trailing,total as u64){Ok(0)=>(),Ok(_)=>return ProcessOutcome::Refused(failure(4,5,4,a+15+total as u64)),Err(_)=>return ProcessOutcome::Refused(failure(12,4,5,a+14+total as u64))}
    let b=a+18+2*total as u64-32;let q=sha(&bytes[..total-32]);if q!=bytes[total-32..]{let mut f=failure(5,1,5,b);f.memory=4_096;return ProcessOutcome::Refused(f)}
    let e=bootstrap_evaluator_authority();
    for (index,(range,expected)) in [(14..46,e),(46..78,PROGRAM_RESOURCE_SHA256),(78..110,CONSTRUCTOR_AUTHORITY),(110..142,SEMANTIC_AUTHORITY)].into_iter().enumerate(){if bytes[range]!=expected{let mut f=failure(6,index as u16+1,5,b+32*(index as u64+1));f.tuple=q;f.program=if index>0{PROGRAM_RESOURCE_SHA256}else{[0;32]};f.memory=4_096;return ProcessOutcome::Refused(f)}}
    let c=b+128;let f=match u32b(&bytes,142){Some(v)=>v as usize,None=>return ProcessOutcome::Refused(failure(7,1,5,c))};let receipt_len=u32b(&bytes,178).unwrap_or(0) as usize;let object_len=u32b(&bytes,214).unwrap_or(0) as usize;let s=u32b(&bytes,250).unwrap_or(0) as usize;
    if f!=284+s||receipt_len!=274||object_len!=38_612||!(253..=4_412).contains(&s)||total!=286+f+274+38_612+s+32{let mut x=failure(7,5,5,c);x.tuple=q;x.program=PROGRAM_RESOURCE_SHA256;x.memory=4_096;return ProcessOutcome::Refused(x)}
    let po=286;let ro=po+f;let oo=ro+274;let io=oo+38_612;
    let d0=c+f as u64+274+38_612+s as u64;let mut section_work=c;for(index,(section,expected))in[(&bytes[po..ro],&bytes[146..178]),(&bytes[ro..oo],&bytes[182..214]),(&bytes[oo..io],&bytes[218..250]),(&bytes[io..io+s],&bytes[254..286])].into_iter().enumerate(){section_work+=section.len()as u64;if sha(section)!=expected{let mut x=failure(8,index as u16+1,5,section_work);x.tuple=q;x.program=PROGRAM_RESOURCE_SHA256;x.memory=4_096;return ProcessOutcome::Refused(x)}}
    if let Err(mut x)=snapshot_match(tfd,&admitted_snapshot,d0){x.tuple=q;x.program=PROGRAM_RESOURCE_SHA256;return ProcessOutcome::Refused(x)}
    let d=d0+14;let mut first=[0u8;128];let mut second=[0u8;128];let mut j=0usize;let mut pending:Option<Failure>=None;
    while j<s {let n=(s-j).min(128);if let Err((detail,xn))=read_window(&tuple,&mut first[..n],(570+j)as u64){let mut x=failure(12,detail,5,d+2*j as u64+xn as u64);x.tuple=q;x.program=PROGRAM_RESOURCE_SHA256;x.memory=4_096;pending=Some(x);break}if let Err((detail,yn))=read_window(&tuple,&mut second[..n],(39_456+s+j)as u64){let mut x=failure(12,detail,5,d+2*j as u64+n as u64+yn as u64);x.tuple=q;x.program=PROGRAM_RESOURCE_SHA256;x.memory=4_096;pending=Some(x);break}if let Some(k)=first[..n].iter().zip(&second[..n]).position(|(x,y)|x!=y){let mut x=failure(9,1,5,d+2*(j+n)as u64+k as u64+1);x.tuple=q;x.program=PROGRAM_RESOURCE_SHA256;x.memory=4_096;x.expected=first[k]as u64;x.actual=second[k]as u64;pending=Some(x);break}j+=n}
    let post_base=pending.map(|x|x.work).unwrap_or(d+3*s as u64);if let Err(mut x)=snapshot_match(tfd,&admitted_snapshot,post_base){x.tuple=q;x.program=PROGRAM_RESOURCE_SHA256;return ProcessOutcome::Refused(x)}if let Some(mut x)=pending{x.work+=14;return ProcessOutcome::Refused(x)}
    let child=match execute_authorized(&bytes[po..ro],&bytes[ro..oo],&bytes[oo..io],&bytes[io..io+s]){Ok(v)=>v,Err(r)=>{if r.ordinal==14&&r.detail<=2{return ProcessOutcome::EvidenceUnavailable}let abi_work=118_302+9*s as u64+a;let(child_work,child_memory)=match refusal_counters(f,s,r){Some(v)=>v,None=>return ProcessOutcome::EvidenceUnavailable};let child=encode_refusal_evidence(&bytes[po..ro],&bytes[oo..io],&bytes[io..io+s],r,child_work,child_memory);if write_exact_at(&evidence,&child.runexe,0).is_err(){return ProcessOutcome::EvidenceUnavailable}let child_len=if let Some(runetc)=child.runetc{if write_exact_at(&evidence,&runetc,224).is_err(){return ProcessOutcome::EvidenceUnavailable}353}else{224};let mut x=failure(r.ordinal,r.detail,6,abi_work);x.result=2;x.child_len=child_len;x.tuple=q;x.program=PROGRAM_RESOURCE_SHA256;x.memory=child_memory;x.expected=r.expected;x.actual=r.actual;return ProcessOutcome::Refused(x)}};
    let abi_work=118_302+9*s as u64+a;
    let mut runenx=[0u8;188];runenx[..8].copy_from_slice(b"RUNENX01");p16(&mut runenx,8,1);runenx[10]=0;runenx[11]=0;p16(&mut runenx,12,0);p16(&mut runenx,14,9);p16(&mut runenx,16,0);runenx[18..50].copy_from_slice(&bytes[total-32..]);runenx[50..82].copy_from_slice(&e);runenx[82..114].copy_from_slice(&PROGRAM_RESOURCE_SHA256);p64(&mut runenx,114,abi_work);p64(&mut runenx,122,child.execution.memory_peak);p64(&mut runenx,130,0);p64(&mut runenx,138,0);p32(&mut runenx,146,353);p32(&mut runenx,150,33_025);let receipt=sha(&runenx[..156]);runenx[156..188].copy_from_slice(&receipt);
    if write_exact_at(&artifact,&child.execution.artifact[..],0).is_err(){return ProcessOutcome::EvidenceUnavailable}
    if write_exact_at(&evidence,&child.runexe,0).is_err()||write_exact_at(&evidence,&child.runetc,224).is_err()||write_exact_at(&evidence,&runenx,353).is_err(){return ProcessOutcome::EvidenceUnavailable}
    ProcessOutcome::Success
}

fn main(){let outcome=run();match outcome{ProcessOutcome::Success=>std::process::exit(0),ProcessOutcome::EvidenceUnavailable=>std::process::exit(2),ProcessOutcome::Refused(f)=>{let e=bootstrap_evaluator_authority();if let Some(text)=std::env::args().nth(7){if let Some(fd)=fd_token(&text){let evidence=unsafe{File::from_raw_fd(fd)};let _=emit_runenx(&evidence,f,e);core::mem::forget(evidence)}}std::process::exit(2)}}}
