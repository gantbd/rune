//! Temporary Rust H4 process projection. Rune remains the sole semantic
//! authority; this executable is not a self-hosting or quarantine claim.

use sha2::{Digest,Sha256};
use shared::native_evaluator_bootstrap::{bootstrap_evaluator_authority,execute_authorized,CONSTRUCTOR_AUTHORITY,PROGRAM_RESOURCE_SHA256};
use std::fs::File;
use std::os::fd::{FromRawFd,RawFd};
use std::os::unix::fs::FileExt;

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
fn write_exact_at(file:&File,mut input:&[u8],mut off:u64)->std::io::Result<()> {while !input.is_empty(){let n=file.write_at(input,off)?;if n==0{return Err(std::io::ErrorKind::WriteZero.into())}off+=n as u64;input=&input[n..];}Ok(())}

fn validate_descriptors(tfd:RawFd,afd:RawFd,efd:RawFd,total:usize)->Option<()> {
    let fds=[0,1,2,tfd,afd,efd];let modes=[libc::O_RDONLY,libc::O_WRONLY,libc::O_WRONLY,libc::O_RDONLY,libc::O_WRONLY,libc::O_WRONLY];
    let sizes=[0i64,0,0,total as i64,0,0];let mut ids=[(0u64,0u64);6];
    for i in 0..6 {unsafe{let mut st:libc::stat=core::mem::zeroed();if libc::fstat(fds[i],&mut st)!=0{return None}let flags=libc::fcntl(fds[i],libc::F_GETFL);if flags<0||(flags&libc::O_ACCMODE)!=modes[i]||(flags&(libc::O_APPEND|libc::O_NONBLOCK))!=0{return None}if (st.st_mode&libc::S_IFMT)!=libc::S_IFREG||(st.st_mode&0o777)!=0o600||st.st_nlink!=0||st.st_size!=sizes[i]{return None}if libc::lseek(fds[i],0,libc::SEEK_CUR)!=0{return None}ids[i]=(st.st_dev as u64,st.st_ino as u64);}}
    for i in 0..6 {for j in 0..i {if ids[i]==ids[j]{return None}}}Some(())
}

fn run()->Option<()> {
    if std::env::vars_os().next().is_some(){return None}
    let args:Vec<String>=std::env::args().skip(1).collect();
    if args.len()!=7||args[0]!="--execute-transducer-v2-native-v1"||args[1]!="--tuple-fd"||args[3]!="--artifact-fd"||args[5]!="--evidence-fd"{return None}
    let tfd=fd_token(&args[2])?;let afd=fd_token(&args[4])?;let efd=fd_token(&args[6])?;
    if tfd==afd||tfd==efd||afd==efd{return None}
    let tuple=unsafe{File::from_raw_fd(tfd)};let artifact=unsafe{File::from_raw_fd(afd)};let evidence=unsafe{File::from_raw_fd(efd)};
    let mut header=[0u8;286];read_exact_at(&tuple,&mut header,0).ok()?;
    if &header[..8]!=b"RUNERT01"||u16b(&header,8)?!=1{return None}
    let total=u32b(&header,10)? as usize;if !(39_994..=48_312).contains(&total){return None}
    validate_descriptors(tfd,afd,efd,total)?;
    let mut bytes=vec![0u8;total];read_exact_at(&tuple,&mut bytes,0).ok()?;
    let mut trailing=[0u8;1];if tuple.read_at(&mut trailing,total as u64).ok()?!=0{return None}
    if sha(&bytes[..total-32])!=bytes[total-32..]{return None}
    let e=bootstrap_evaluator_authority();
    if bytes[14..46]!=e||bytes[46..78]!=PROGRAM_RESOURCE_SHA256||bytes[78..110]!=CONSTRUCTOR_AUTHORITY||bytes[110..142]!=SEMANTIC_AUTHORITY{return None}
    let f=u32b(&bytes,142)? as usize;let receipt_len=u32b(&bytes,178)? as usize;let object_len=u32b(&bytes,214)? as usize;let s=u32b(&bytes,250)? as usize;
    if f!=284+s||receipt_len!=274||object_len!=38_612||!(253..=4_412).contains(&s)||total!=286+f+274+38_612+s+32{return None}
    let po=286;let ro=po+f;let oo=ro+274;let io=oo+38_612;
    if sha(&bytes[po..ro])!=bytes[146..178]||sha(&bytes[ro..oo])!=bytes[182..214]||sha(&bytes[oo..io])!=bytes[218..250]||sha(&bytes[io..io+s])!=bytes[254..286]{return None}
    if bytes[po+284..po+284+s]!=bytes[io..io+s]{return None}
    let child=execute_authorized(&bytes[po..ro],&bytes[ro..oo],&bytes[oo..io],&bytes[io..io+s]).ok()?;
    let argv_work=args.iter().map(|x|2+x.len()).sum::<usize>() as u64;
    let abi_work=118_302+9*s as u64+argv_work;
    let mut runenx=[0u8;188];runenx[..8].copy_from_slice(b"RUNENX01");p16(&mut runenx,8,1);runenx[10]=0;runenx[11]=0;p16(&mut runenx,12,0);p16(&mut runenx,14,9);p16(&mut runenx,16,0);runenx[18..50].copy_from_slice(&bytes[total-32..]);runenx[50..82].copy_from_slice(&e);runenx[82..114].copy_from_slice(&PROGRAM_RESOURCE_SHA256);p64(&mut runenx,114,abi_work);p64(&mut runenx,122,child.execution.memory_peak);p64(&mut runenx,130,0);p64(&mut runenx,138,0);p32(&mut runenx,146,353);p32(&mut runenx,150,33_025);let receipt=sha(&runenx[..156]);runenx[156..188].copy_from_slice(&receipt);
    write_exact_at(&artifact,&child.execution.artifact[..],0).ok()?;
    write_exact_at(&evidence,&child.runexe,0).ok()?;write_exact_at(&evidence,&child.runetc,224).ok()?;write_exact_at(&evidence,&runenx,353).ok()?;
    Some(())
}

fn main(){std::process::exit(if run().is_some(){0}else{2})}
