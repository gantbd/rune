use sha2::{Digest,Sha256};
use shared::native_evaluator_bootstrap::{bootstrap_evaluator_authority,encode_refusal_evidence,execute,execute_authorized,refusal_counters,CONSTRUCTOR_AUTHORITY,PROGRAM_RESOURCE_SHA256};
use std::io::{Read,Seek,SeekFrom,Write};
use std::os::fd::AsRawFd;
use std::os::unix::fs::PermissionsExt;
use std::process::Stdio;

fn fixture(name: &str) -> Vec<u8> {
    let root = std::env::var_os("H4_FIXTURE_DIR").expect("H4_FIXTURE_DIR");
    std::fs::read(std::path::Path::new(&root).join(name)).unwrap()
}

fn sha(bytes:&[u8])->[u8;32]{Sha256::digest(bytes).into()}
fn p16(v:&mut[u8],o:usize,n:u16){v[o..o+2].copy_from_slice(&n.to_be_bytes())}
fn p32(v:&mut[u8],o:usize,n:u32){v[o..o+4].copy_from_slice(&n.to_be_bytes())}
fn clear_cloexec(fd:i32){unsafe{let flags=libc::fcntl(fd,libc::F_GETFD);assert!(flags>=0);assert_eq!(libc::fcntl(fd,libc::F_SETFD,flags & !libc::FD_CLOEXEC),0)}}

fn tuple_fixture(size:usize)->Vec<u8>{let plan=fixture(&format!("{size}.plan"));let receipt=fixture(&format!("{size}.receipt"));let object=fixture(&format!("{size}.object"));let input=fixture(&format!("{size}.input"));let total=286+plan.len()+receipt.len()+object.len()+input.len()+32;let mut tuple=vec![0u8;total];tuple[..8].copy_from_slice(b"RUNERT01");p16(&mut tuple,8,1);p32(&mut tuple,10,total as u32);tuple[14..46].copy_from_slice(&bootstrap_evaluator_authority());tuple[46..78].copy_from_slice(&PROGRAM_RESOURCE_SHA256);tuple[78..110].copy_from_slice(&CONSTRUCTOR_AUTHORITY);tuple[110..142].copy_from_slice(&hex::decode("b5bf042a1d3a18b957d21de0bce7a212e32f76cbbe63acd680fd8ae67ec32cf2").unwrap());p32(&mut tuple,142,plan.len()as u32);tuple[146..178].copy_from_slice(&sha(&plan));p32(&mut tuple,178,receipt.len()as u32);tuple[182..214].copy_from_slice(&sha(&receipt));p32(&mut tuple,214,object.len()as u32);tuple[218..250].copy_from_slice(&sha(&object));p32(&mut tuple,250,input.len()as u32);tuple[254..286].copy_from_slice(&sha(&input));let mut p=286;for v in [&plan[..],&receipt[..],&object[..],&input[..]]{tuple[p..p+v.len()].copy_from_slice(v);p+=v.len()}let q=sha(&tuple[..total-32]);tuple[total-32..].copy_from_slice(&q);tuple}

#[derive(Clone,Copy)]enum EvidenceMode{Admitted,ReadOnly,Linked}
fn run_private_tuple(tuple:&[u8],mode:EvidenceMode,broken_fd:Option<usize>)->(i32,Vec<u8>,Vec<u8>,u64){let root=std::env::temp_dir().join(format!("rune-h4-order-{}-{}",std::process::id(),tuple[0]));let _=std::fs::remove_dir_all(&root);std::fs::create_dir(&root).unwrap();let channel=|name:&str,linked:bool|{let path=root.join(name);let creator=std::fs::OpenOptions::new().read(true).write(true).create_new(true).open(&path).unwrap();std::fs::set_permissions(&path,std::fs::Permissions::from_mode(0o600)).unwrap();let read=std::fs::File::open(&path).unwrap();let write=std::fs::OpenOptions::new().write(true).open(&path).unwrap();if !linked{std::fs::remove_file(path).unwrap()}drop(creator);(read,write)};let(si,sw)=channel("i",broken_fd==Some(0));drop(sw);let(so,sow)=channel("o",broken_fd==Some(1));let(se,sew)=channel("s",false);let(tf,mut tw)=channel("t",false);tw.write_all(tuple).unwrap();drop(tw);let(mut af,aw)=channel("a",false);let ep=root.join("e");let creator=std::fs::OpenOptions::new().read(true).write(true).create_new(true).open(&ep).unwrap();std::fs::set_permissions(&ep,std::fs::Permissions::from_mode(0o600)).unwrap();let mut er=std::fs::File::open(&ep).unwrap();let ew=std::fs::OpenOptions::new().write(true).open(&ep).unwrap();if !matches!(mode,EvidenceMode::Linked){std::fs::remove_file(&ep).unwrap()}drop(creator);let efd=if matches!(mode,EvidenceMode::ReadOnly){er.as_raw_fd()}else{ew.as_raw_fd()};for fd in[tf.as_raw_fd(),aw.as_raw_fd(),efd]{clear_cloexec(fd)}let ts=tf.as_raw_fd().to_string();let as_=aw.as_raw_fd().to_string();let es=efd.to_string();let args=["--execute-transducer-v2-native-v1","--tuple-fd",&ts,"--artifact-fd",&as_,"--evidence-fd",&es];let argv_work=args.iter().map(|x|2+x.len()).sum::<usize>()as u64;let mut child=std::process::Command::new(env!("CARGO_BIN_EXE_rune-h4-evaluator-bootstrap")).env_clear().stdin(Stdio::from(si)).stdout(Stdio::from(sow)).stderr(Stdio::from(sew)).args(args).spawn().unwrap();drop(aw);drop(ew);let status=child.wait().unwrap().code().unwrap();assert_eq!(so.metadata().unwrap().len(),0);assert_eq!(se.metadata().unwrap().len(),0);let mut artifact=Vec::new();af.seek(SeekFrom::Start(0)).unwrap();af.read_to_end(&mut artifact).unwrap();let mut evidence=Vec::new();er.seek(SeekFrom::Start(0)).unwrap();er.read_to_end(&mut evidence).unwrap();let _=std::fs::remove_file(ep);std::fs::remove_dir_all(root).unwrap();(status,artifact,evidence,argv_work)}

#[test]
fn reproduces_h2_zero_and_max_artifacts() {
    for size in [253usize, 4_412] {
        let object=fixture(&format!("{size}.object"));
        let input=fixture(&format!("{size}.input"));
        let expected=fixture(&format!("{size}.artifact"));
        let actual=execute(&object,&input).unwrap();
        assert_eq!(&actual.artifact[..],expected);
        assert_eq!(actual.work_used,98_657+size as u64);
        assert_eq!(actual.memory_peak,(33_025+size+4_096) as u64);
        assert_eq!(actual.phase_count,32);
        let plan=fixture(&format!("{size}.plan"));
        let receipt=fixture(&format!("{size}.receipt"));
        let full=execute_authorized(&plan,&receipt,&object,&input).unwrap();
        assert_eq!(&full.execution.artifact[..],expected);
        assert_eq!(&full.runexe[..],fixture(&format!("{size}.runexe")));
        assert_eq!(&full.runetc[..],fixture(&format!("{size}.runetc")));
    }
}

#[test]
fn private_process_reproduces_h2_artifact_and_evidence() {
    let plan=fixture("253.plan");let receipt=fixture("253.receipt");let object=fixture("253.object");let input=fixture("253.input");
    let total=286+plan.len()+receipt.len()+object.len()+input.len()+32;let mut tuple=vec![0u8;total];tuple[..8].copy_from_slice(b"RUNERT01");p16(&mut tuple,8,1);p32(&mut tuple,10,total as u32);tuple[14..46].copy_from_slice(&bootstrap_evaluator_authority());tuple[46..78].copy_from_slice(&PROGRAM_RESOURCE_SHA256);tuple[78..110].copy_from_slice(&CONSTRUCTOR_AUTHORITY);tuple[110..142].copy_from_slice(&hex::decode("b5bf042a1d3a18b957d21de0bce7a212e32f76cbbe63acd680fd8ae67ec32cf2").unwrap());p32(&mut tuple,142,plan.len() as u32);tuple[146..178].copy_from_slice(&sha(&plan));p32(&mut tuple,178,receipt.len() as u32);tuple[182..214].copy_from_slice(&sha(&receipt));p32(&mut tuple,214,object.len() as u32);tuple[218..250].copy_from_slice(&sha(&object));p32(&mut tuple,250,input.len() as u32);tuple[254..286].copy_from_slice(&sha(&input));let mut p=286;for section in [&plan[..],&receipt[..],&object[..],&input[..]]{tuple[p..p+section.len()].copy_from_slice(section);p+=section.len();}let q=sha(&tuple[..total-32]);tuple[total-32..].copy_from_slice(&q);
    let root=std::env::temp_dir().join(format!("rune-h4-rust-{}",std::process::id()));let _=std::fs::remove_dir_all(&root);std::fs::create_dir(&root).unwrap();
    let channel=|name:&str|{let path=root.join(name);let creator=std::fs::OpenOptions::new().read(true).write(true).create_new(true).open(&path).unwrap();std::fs::set_permissions(&path,std::fs::Permissions::from_mode(0o600)).unwrap();let read=std::fs::File::open(&path).unwrap();let write=std::fs::OpenOptions::new().write(true).open(&path).unwrap();std::fs::remove_file(path).unwrap();drop(creator);(read,write)};
    let (stdin_r,stdin_w)=channel("stdin");drop(stdin_w);let (stdout_r,stdout_w)=channel("stdout");let (stderr_r,stderr_w)=channel("stderr");let (tf,mut tw)=channel("tuple");tw.write_all(&tuple).unwrap();drop(tw);let (mut af,aw)=channel("artifact");let (mut ef,ew)=channel("evidence");for fd in [tf.as_raw_fd(),aw.as_raw_fd(),ew.as_raw_fd()]{clear_cloexec(fd)}
    let exe=env!("CARGO_BIN_EXE_rune-h4-evaluator-bootstrap");let mut child=std::process::Command::new(exe).env_clear().stdin(Stdio::from(stdin_r)).stdout(Stdio::from(stdout_w)).stderr(Stdio::from(stderr_w)).args(["--execute-transducer-v2-native-v1","--tuple-fd",&tf.as_raw_fd().to_string(),"--artifact-fd",&aw.as_raw_fd().to_string(),"--evidence-fd",&ew.as_raw_fd().to_string()]).spawn().unwrap();drop(aw);drop(ew);let status=child.wait().unwrap();assert_eq!(status.code(),Some(0));assert_eq!(stdout_r.metadata().unwrap().len(),0);assert_eq!(stderr_r.metadata().unwrap().len(),0);
    let mut actual=Vec::new();af.seek(SeekFrom::Start(0)).unwrap();af.read_to_end(&mut actual).unwrap();assert_eq!(actual,fixture("253.artifact"));let mut evidence=Vec::new();ef.seek(SeekFrom::Start(0)).unwrap();ef.read_to_end(&mut evidence).unwrap();assert_eq!(evidence.len(),541);assert_eq!(&evidence[..224],&fixture("253.runexe"));assert_eq!(&evidence[224..353],&fixture("253.runetc"));assert_eq!(&evidence[353..361],b"RUNENX01");assert_eq!(&evidence[509..541],&sha(&evidence[353..509]));
    std::fs::remove_dir_all(root).unwrap();
}

fn reseal(mut object:Vec<u8>)->Vec<u8>{
    let scalar=32_860usize;let span=36_462usize;let hash=38_032usize;let write=38_226usize;let verify=38_484usize;
    let mut h=Sha256::new();h.update(b"RUNEFI02");h.update(&object[14..174]);h.update(&object[174..178]);h.update(&object[190..222]);h.update(sha(&object[scalar..scalar+50*72]));h.update(sha(&object[span..span+28*56]));h.update(sha(&object[hash..hash+4*48]));h.update(sha(&object[write..write+8*32]));h.update(&object[verify+9..verify+41]);let final_id:[u8;32]=h.finalize().into();object[verify+48+9..verify+48+41].copy_from_slice(&final_id);let object_sha=sha(&object[..object.len()-32]);let n=object.len();object[n-32..].copy_from_slice(&object_sha);object
}

#[test]
fn rejects_fully_resealed_alternate_family() {
    let input=fixture("253.input");let mut object=fixture("253.object");
    object[32_860+8]^=1;object=reseal(object);
    let refusal=execute(&object,&input).unwrap_err();assert_eq!(refusal.ordinal,5);
    let mut coverage=fixture("253.object");coverage[38_484+9]^=1;coverage=reseal(coverage);
    assert!(execute(&coverage,&input).is_err());
    let mut barrier=fixture("253.object");barrier[38_032+10]^=1;barrier=reseal(barrier);
    assert!(execute(&barrier,&input).is_err());
}

#[test]
fn child_refusal_uses_reached_counters_and_identity_prefix() {
    let mut plan=fixture("253.plan");let receipt=fixture("253.receipt");let object=fixture("253.object");let input=fixture("253.input");
    plan[0]^=1;let refusal=match execute_authorized(&plan,&receipt,&object,&input){Err(v)=>v,Ok(_)=>panic!("mutated plan admitted")};
    let(work,memory)=refusal_counters(plan.len(),input.len(),refusal).expect("closed refusal row");assert!(work>0);let evidence=encode_refusal_evidence(&plan,&object,&input,refusal,work,memory);
    assert_eq!(u64::from_be_bytes(evidence.runexe[124..132].try_into().unwrap()),work);assert_eq!(u64::from_be_bytes(evidence.runexe[132..140].try_into().unwrap()),memory);
    assert_eq!(&evidence.runexe[16..80],&[0u8;64]);assert_eq!(&evidence.runexe[192..],&sha(&evidence.runexe[..192]));
    let public=evidence.runetc.expect("closed refusal map");assert_eq!(u64::from_be_bytes(public[113..121].try_into().unwrap()),0);
}

#[test]
fn descriptor_admission_precedes_tuple_refusal_evidence() {
    let mut bad=tuple_fixture(253);bad[0]^=1;
    let(status,artifact,evidence,_)=run_private_tuple(&bad,EvidenceMode::ReadOnly,None);assert_eq!(status,2);assert!(artifact.is_empty());assert!(evidence.is_empty());
    let(status,artifact,evidence,_)=run_private_tuple(&bad,EvidenceMode::Linked,None);assert_eq!(status,2);assert!(artifact.is_empty());assert!(evidence.is_empty());
    let(status,artifact,evidence,_)=run_private_tuple(&bad,EvidenceMode::Admitted,None);assert_eq!(status,2);assert!(artifact.is_empty());assert_eq!(evidence.len(),188);assert_eq!((evidence[11],u16::from_be_bytes([evidence[12],evidence[13]])),(4,1));assert_eq!(&evidence[156..],&sha(&evidence[..156]));
}

#[test]
fn cached_descriptor_facts_keep_canonical_first_witness_order(){let tuple=tuple_fixture(253);let(_,_,fd0,a0)=run_private_tuple(&tuple,EvidenceMode::Admitted,Some(0));let(_,_,fd1,a1)=run_private_tuple(&tuple,EvidenceMode::Admitted,Some(1));for evidence in [&fd0,&fd1]{assert_eq!(evidence.len(),188);assert_eq!((evidence[11],u16::from_be_bytes([evidence[12],evidence[13]])),(3,5))}let w0=u64::from_be_bytes(fd0[114..122].try_into().unwrap());let w1=u64::from_be_bytes(fd1[114..122].try_into().unwrap());assert_eq!(w0,a0+8);assert_eq!(w1,a1+9);}

mod hex { pub fn decode(s:&str)->Result<Vec<u8>,()> {let b=s.as_bytes();if b.len()%2!=0{return Err(())}Ok((0..b.len()/2).map(|i|(n(b[2*i])<<4)|n(b[2*i+1])).collect())}fn n(c:u8)->u8{if c<=b'9'{c-b'0'}else{c-b'a'+10}} }

#[test]
fn wrong_evaluator_authority_emits_typed_runenx() {
    let plan=fixture("253.plan");let receipt=fixture("253.receipt");let object=fixture("253.object");let input=fixture("253.input");let total=286+plan.len()+receipt.len()+object.len()+input.len()+32;let mut tuple=vec![0u8;total];tuple[..8].copy_from_slice(b"RUNERT01");p16(&mut tuple,8,1);p32(&mut tuple,10,total as u32);tuple[14..46].copy_from_slice(&bootstrap_evaluator_authority());tuple[14]^=1;tuple[46..78].copy_from_slice(&PROGRAM_RESOURCE_SHA256);tuple[78..110].copy_from_slice(&CONSTRUCTOR_AUTHORITY);tuple[110..142].copy_from_slice(&hex::decode("b5bf042a1d3a18b957d21de0bce7a212e32f76cbbe63acd680fd8ae67ec32cf2").unwrap());p32(&mut tuple,142,plan.len()as u32);tuple[146..178].copy_from_slice(&sha(&plan));p32(&mut tuple,178,274);tuple[182..214].copy_from_slice(&sha(&receipt));p32(&mut tuple,214,38612);tuple[218..250].copy_from_slice(&sha(&object));p32(&mut tuple,250,input.len()as u32);tuple[254..286].copy_from_slice(&sha(&input));let mut p=286;for v in [&plan[..],&receipt[..],&object[..],&input[..]]{tuple[p..p+v.len()].copy_from_slice(v);p+=v.len()}let q=sha(&tuple[..total-32]);tuple[total-32..].copy_from_slice(&q);
    let root=std::env::temp_dir().join(format!("rune-h4-refusal-{}",std::process::id()));let _=std::fs::remove_dir_all(&root);std::fs::create_dir(&root).unwrap();let channel=|name:&str|{let path=root.join(name);let creator=std::fs::OpenOptions::new().read(true).write(true).create_new(true).open(&path).unwrap();std::fs::set_permissions(&path,std::fs::Permissions::from_mode(0o600)).unwrap();let read=std::fs::File::open(&path).unwrap();let write=std::fs::OpenOptions::new().write(true).open(&path).unwrap();std::fs::remove_file(path).unwrap();drop(creator);(read,write)};let(si,sw)=channel("i");drop(sw);let(so,sow)=channel("o");let(se,sew)=channel("e");let(tf,mut tw)=channel("t");tw.write_all(&tuple).unwrap();drop(tw);let(af,aw)=channel("a");let(mut ef,ew)=channel("x");for fd in[tf.as_raw_fd(),aw.as_raw_fd(),ew.as_raw_fd()]{clear_cloexec(fd)}let mut child=std::process::Command::new(env!("CARGO_BIN_EXE_rune-h4-evaluator-bootstrap")).env_clear().stdin(Stdio::from(si)).stdout(Stdio::from(sow)).stderr(Stdio::from(sew)).args(["--execute-transducer-v2-native-v1","--tuple-fd",&tf.as_raw_fd().to_string(),"--artifact-fd",&aw.as_raw_fd().to_string(),"--evidence-fd",&ew.as_raw_fd().to_string()]).spawn().unwrap();drop(aw);drop(ew);let status=child.wait().unwrap();assert_eq!(status.code(),Some(2));assert_eq!(so.metadata().unwrap().len(),0);assert_eq!(se.metadata().unwrap().len(),0);assert_eq!(af.metadata().unwrap().len(),0);let mut evidence=Vec::new();ef.seek(SeekFrom::Start(0)).unwrap();ef.read_to_end(&mut evidence).unwrap();assert_eq!(evidence.len(),188);assert_eq!(&evidence[..8],b"RUNENX01");assert_eq!((evidence[11],u16::from_be_bytes([evidence[12],evidence[13]])),(6,1));assert_eq!(&evidence[156..],&sha(&evidence[..156]));std::fs::remove_dir_all(root).unwrap();
}
