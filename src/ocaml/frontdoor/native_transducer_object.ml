let digest = Finite_input_sha256.digest

let digest_of_hex value =
  match Byte_chunk_materialize_v4.of_hex value with
  | Ok bytes when String.length bytes = 32 -> bytes
  | _ -> invalid_arg "invalid transducer authority digest"

let language_sha = Weave_core.lifecycle_digest
let profile_sha = Weave_core.profile_digest
let target_source_sha =
  digest_of_hex "b6a6a191a9bbcbfdbd78706fa807507f35bacc9b301b6d55ef05294db36cdded"
let target_ir_sha =
  digest_of_hex "c44cc1fd5eac97a10b3ce695aea48c8ae81c069d6ccea54aa85b8f04b696f2ba"
let target_sha =
  digest_of_hex "faabbea310d9a005aedf592c58323fde53347879093be7c53aea3b1c5110df2e"

let add_u8 b v = Buffer.add_char b (Char.chr (v land 0xff))
let add_u16 b v = add_u8 b (v lsr 8); add_u8 b v
let add_u32 b v = for n = 3 downto 0 do add_u8 b (v lsr (n * 8)) done
let add_u64 b v =
  for n = 7 downto 0 do
    add_u8 b (Int64.to_int (Int64.logand (Int64.shift_right_logical v (n * 8)) 0xffL))
  done
let set_u8 b o v = Bytes.set b o (Char.chr (v land 0xff))
let set_u32le b o v = for n = 0 to 3 do set_u8 b (o+n) (Int32.to_int (Int32.logand (Int32.shift_right_logical v (n*8)) 0xffl)) done
let set_u64le b o v = for n = 0 to 7 do set_u8 b (o+n) (Int64.to_int (Int64.logand (Int64.shift_right_logical v (n*8)) 0xffL)) done
let set_u32be b o v = for n = 0 to 3 do set_u8 b (o+n) (Int32.to_int (Int32.logand (Int32.shift_right_logical v ((3-n)*8)) 0xffl)) done
let set_u64be b o v = for n = 0 to 7 do set_u8 b (o+n) (Int64.to_int (Int64.logand (Int64.shift_right_logical v ((7-n)*8)) 0xffL)) done
let set_string b o s = Bytes.blit_string s 0 b o (String.length s)
let set_name16 b o s = if String.length s > 16 then invalid_arg "name"; set_string b o s

let set_segment b o ~name ~vmaddr ~vmsize ~fileoff ~filesize ~maxprot ~initprot ~nsects ~flags ~cmdsize =
  set_u32le b o 0x19l; set_u32le b (o+4) (Int32.of_int cmdsize); set_name16 b (o+8) name;
  set_u64le b (o+24) vmaddr; set_u64le b (o+32) vmsize; set_u64le b (o+40) fileoff;
  set_u64le b (o+48) filesize; set_u32le b (o+56) (Int32.of_int maxprot);
  set_u32le b (o+60) (Int32.of_int initprot); set_u32le b (o+64) (Int32.of_int nsects);
  set_u32le b (o+68) (Int32.of_int flags)

let set_section b o ~sect ~seg ~addr ~size ~fileoff ~align ~flags =
  set_name16 b o sect; set_name16 b (o+16) seg; set_u64le b (o+32) addr;
  set_u64le b (o+40) size; set_u32le b (o+48) (Int32.of_int fileoff);
  set_u32le b (o+52) (Int32.of_int align); set_u32le b (o+64) flags

let fixed_prefix () =
  let b = Bytes.make 944 '\000' in
  set_u32le b 0 0xfeedfacfl; set_u32le b 4 0x0100000cl; set_u32le b 8 0l;
  set_u32le b 12 2l; set_u32le b 16 11l; set_u32le b 20 752l;
  set_u32le b 24 0x00200085l; set_u32le b 28 0l;
  set_segment b 32 ~name:"__PAGEZERO" ~vmaddr:0L ~vmsize:0x1_0000_0000L
    ~fileoff:0L ~filesize:0L ~maxprot:0 ~initprot:0 ~nsects:0 ~flags:0 ~cmdsize:72;
  set_segment b 104 ~name:"__TEXT" ~vmaddr:0x1_0000_0000L ~vmsize:0x4000L
    ~fileoff:0L ~filesize:0x4000L ~maxprot:5 ~initprot:5 ~nsects:2 ~flags:0 ~cmdsize:232;
  set_section b 176 ~sect:"__text" ~seg:"__TEXT" ~addr:0x1_0000_0310L
    ~size:152L ~fileoff:784 ~align:2 ~flags:0x80000400l;
  set_section b 256 ~sect:"__const" ~seg:"__TEXT" ~addr:0x1_0000_03b0L
    ~size:0L ~fileoff:944 ~align:4 ~flags:0l;
  set_segment b 336 ~name:"__DATA_CONST" ~vmaddr:0x1_0000_4000L ~vmsize:0x4000L
    ~fileoff:0x4000L ~filesize:0x4000L ~maxprot:3 ~initprot:3 ~nsects:1 ~flags:0x10 ~cmdsize:152;
  set_section b 408 ~sect:"__got" ~seg:"__DATA_CONST" ~addr:0x1_0000_4000L
    ~size:16L ~fileoff:0x4000 ~align:3 ~flags:0l;
  set_segment b 488 ~name:"__LINKEDIT" ~vmaddr:0x1_0000_8000L ~vmsize:0x4000L
    ~fileoff:0x8000L ~filesize:257L ~maxprot:1 ~initprot:1 ~nsects:0 ~flags:0 ~cmdsize:72;
  set_u32le b 560 0x80000022l; set_u32le b 564 48l; set_u32le b 576 0x8000l; set_u32le b 580 22l;
  set_u32le b 608 0x0el; set_u32le b 612 32l; set_u32le b 616 12l; set_string b 620 "/usr/lib/dyld";
  set_u32le b 640 0x0cl; set_u32le b 644 56l; set_u32le b 648 24l; set_u32le b 652 2l;
  set_u32le b 656 0x054f0000l; set_u32le b 660 0x00010000l; set_string b 664 "/usr/lib/libSystem.B.dylib";
  set_u32le b 696 0x1bl; set_u32le b 700 24l;
  set_u32le b 720 0x32l; set_u32le b 724 24l; set_u32le b 728 1l;
  set_u32le b 732 0x001a0000l; set_u32le b 736 0x001b0000l;
  set_u32le b 744 0x80000028l; set_u32le b 748 24l; set_u64le b 752 784L;
  set_u32le b 768 0x1dl; set_u32le b 772 16l; set_u32le b 776 0x8020l; set_u32le b 780 225l;
  let words = [|0x7100041fl;0x54000221l;0x90000001l;0x910ec021l;0xd2800020l;0l;
    0x90000030l;0xf9400210l;0xd63f0200l;0l;0xeb03001fl;0x540002c1l;0xd2800000l;
    0x90000030l;0xf9400610l;0xd63f0200l;0xd4200000l;0xd4200000l;0l;0l;
    0xd2800040l;0xd2800a02l;0x90000030l;0xf9400210l;0xd63f0200l;0l;
    0xeb03001fl;0x540000c1l;0xd2800040l;0x90000030l;0xf9400610l;0xd63f0200l;
    0xd4200000l;0xd2800940l;0x90000030l;0xf9400610l;0xd63f0200l;0xd4200000l|] in
  Array.iteri (fun i w -> set_u32le b (784+4*i) w) words; b

let signature_prefix () =
  let b = Bytes.make 161 '\000' in
  set_string b 0 "\x11\x51\x72\x00\x40\x5f\x77\x72\x69\x74\x65\x00\x90\x40\x5f\x65\x78\x69\x74\x00\x90\x00";
  set_u32be b 32 0xfade0cc0l; set_u32be b 36 225l; set_u32be b 40 1l;
  set_u32be b 48 20l; let cd=52 in set_u32be b cd 0xfade0c02l;
  set_u32be b (cd+4) 205l; set_u32be b (cd+8) 0x00020400l; set_u32be b (cd+12) 2l;
  set_u32be b (cd+16) 109l; set_u32be b (cd+20) 88l; set_u32be b (cd+28) 3l;
  set_u32be b (cd+32) 32800l; set_u8 b (cd+36) 32; set_u8 b (cd+37) 2;
  set_u8 b (cd+39) 14; set_u64be b (cd+56) 32800L; set_u64be b (cd+72) 16384L;
  set_u64be b (cd+80) 1L; set_string b (cd+88) "rune.bcm4.literal.v1"; b

let runtime_tail ~plan_sha ~object_sha =
  let b = Buffer.create 282 in
  Buffer.add_string b "RUNENR01"; add_u16 b 1; Buffer.add_string b plan_sha;
  Buffer.add_string b target_sha; add_u16 b 1; add_u16 b 1; add_u16 b 2;
  Buffer.add_string b "RUNENL01"; add_u16 b 1; Buffer.add_string b plan_sha;
  Buffer.add_string b target_sha; Buffer.add_string b object_sha;
  Buffer.add_string b profile_sha; Buffer.add_string b profile_sha;
  Buffer.add_string b target_source_sha;
  let s=Buffer.contents b in if String.length s<>282 then invalid_arg "tail"; s

type scalar = { typ:int; kind:int; left:int; right:int; literal:int64; minv:int64; maxv:int64 }
type span = { kind:int; a:int; b:int; source_offset:int; length_row:int; constant_offset:int;
              exact_length:int; result_sha:string; dependent:bool; value:string option }

let encode_scalar_row id r =
  let b=Buffer.create 72 in add_u16 b id; add_u8 b r.typ; add_u8 b r.kind;
  add_u16 b r.left; add_u16 b r.right; add_u64 b r.literal; add_u64 b r.minv;
  add_u64 b r.maxv; Buffer.add_string b (String.make 40 '\000'); Buffer.contents b

let encode_span_row id r =
  let b=Buffer.create 56 in add_u16 b id; add_u8 b r.kind;
  add_u8 b (if r.kind=5 then 2 else if r.kind=3 || r.kind=4 then 1 else 0);
  add_u16 b r.a; add_u16 b r.b; add_u16 b r.source_offset; add_u16 b r.length_row;
  add_u32 b r.constant_offset; add_u32 b r.exact_length; Buffer.add_string b r.result_sha;
  Buffer.add_string b (String.make 4 '\000'); Buffer.contents b

let constructor_receipt ~plan ~object_sha ~observation ~entry ~transducer =
  let b = Buffer.create 274 in
  Buffer.add_string b "RUNEXC01";
  add_u16 b 1;
  add_u32 b (String.length plan);
  Buffer.add_string b (digest plan);
  Buffer.add_string b object_sha;
  add_u32 b (String.length observation);
  Buffer.add_string b (digest observation);
  Buffer.add_string b (digest entry);
  Buffer.add_string b target_sha;
  Buffer.add_string b profile_sha;
  Buffer.add_string b (digest transducer);
  let prefix = Buffer.contents b in
  if String.length prefix <> 242 then invalid_arg "constructor receipt prefix";
  Buffer.add_string b (digest prefix);
  let receipt = Buffer.contents b in
  if String.length receipt <> 274 then invalid_arg "constructor receipt";
  receipt

let build ~plan_sha ~object_sha ~observation =
  let s=String.length observation in if s<253 || s>4412 then invalid_arg "observation";
  let constants=Buffer.create 33025 in
  let add_constant value = let o=Buffer.length constants in Buffer.add_string constants value; (o,String.length value) in
  let p=fixed_prefix () in
  let pieces = [Bytes.sub_string p 0 296;Bytes.sub_string p 300 404;Bytes.sub_string p 720 84;
    Bytes.sub_string p 808 12;Bytes.sub_string p 824 32;Bytes.sub_string p 864 20;Bytes.sub_string p 888 56] in
  let piece_refs=List.map add_constant pieces in
  let tail_ref=add_constant (runtime_tail ~plan_sha ~object_sha ^ String.make 31289 '\000') in
  let sig_ref=add_constant (Bytes.unsafe_to_string (signature_prefix ())) in
  let constant_bytes=Buffer.contents constants in if String.length constant_bytes>33025 then invalid_arg "constants";
  let scalars=ref [{typ=1;kind=2;left=0xffff;right=0xffff;literal=0L;minv=253L;maxv=4412L}] in
  let consts:(string,int) Hashtbl.t=Hashtbl.create 48 in
  let add_row r=let id=List.length !scalars in if id>=50 then invalid_arg ("scalar cap " ^ string_of_int id);scalars:=!scalars@[r];id in
  let const ?(typ=1) v = let k=string_of_int typ^":"^Int64.to_string v in match Hashtbl.find_opt consts k with
    |Some id->id|None->let id=add_row {typ;kind=1;left=0xffff;right=0xffff;literal=v;minv=v;maxv=v} in Hashtbl.add consts k id;id in
  let op ?(typ=1) kind a b minv maxv=add_row {typ;kind;left=a;right=b;literal=0L;minv;maxv} in
  let c0=const 0L and c704=const 704L and c720=const 720L and c224=const 224L
  and c944=const 944L and c31824=const 31824L and c32768=const 32768L
  and c161=const 161L and c32929=const 32929L and c32=const 32L
  and c32800=const 32800L and c16384=const 16384L and c282=const 282L in
  let c4096=const 4096L and c29=const 29L and c10=const 10L in
  let shifted=op ~typ:2 5 0 c32 8096L 141184L in
  let word base=op ~typ:2 11 (const ~typ:2 base) shifted base 0xffffffffL in
  let word5=word 0xd2800002L and word9=word 0xd2800003L
  and word25=const ~typ:2 0xd2800a03L in
  let sum944=op 3 c944 0 1197L 5356L in let d=op 6 sum944 c4096 0L 1L in
  let page=op 9 d c29 0L 0x20000000L in
  let word18=op ~typ:2 11 (const ~typ:2 0x90000001L) page 0x90000001L 0xffffffffL in
  let r=op 7 sum944 c4096 0L 4095L in let rs=op 9 r c10 0L 0x3ffc00L in
  let word19=op ~typ:2 11 (const ~typ:2 0x91000021L) rs 0x91000021L 0xffffffffL in
  let section_size=op ~typ:2 3 0 c282 535L 4694L in
  let spans=ref [] in
  let add_span r=let id=List.length !spans in if id>=48 then invalid_arg "span cap";spans:=!spans@[r];id in
  let cspan (o,n) = add_span {kind=1;a=0xffff;b=0xffff;source_offset=0xffff;length_row=const(Int64.of_int n);
    constant_offset=o;exact_length=n;result_sha=digest(String.sub constant_bytes o n);dependent=false;value=Some(String.sub constant_bytes o n)} in
  let espan scalar typ = let bytes=typ/8 in add_span {kind=3;a=scalar;b=0xffff;source_offset=0xffff;
    length_row=const(Int64.of_int bytes);constant_offset=0;exact_length=bytes;result_sha=String.make 32 '\000';dependent=true;value=None} in
  let concat a b maxlen = let sa=List.nth !spans a and sb=List.nth !spans b in
    let dep=sa.dependent||sb.dependent in let value=match sa.value,sb.value with Some x,Some y->Some(x^y)|_->None in
    add_span {kind=5;a;b;source_offset=0xffff;length_row=const(Int64.of_int maxlen);constant_offset=0;exact_length=maxlen;
      result_sha=(match value with Some v->digest v|None->String.make 32 '\000');dependent=dep;value} in
  let chain ids lengths = match ids,lengths with
    |h::t,lh::lt->fst(List.fold_left2(fun(acc,n)id len->(concat acc id (n+len),n+len))(h,lh)t lt)
    |_->invalid_arg "chain" in
  let ps=List.map cspan piece_refs in
  let pre=chain [List.nth ps 0;espan section_size 32;List.nth ps 1] [296;4;404] in
  let word5_span=espan word5 32 and word9_span=espan word9 32
  and word18_span=espan word18 32 and word19_span=espan word19 32
  and word25_span=espan word25 32 in
  let post16=concat word5_span (List.nth ps 3) 16 in
  let post20=concat post16 word9_span 20 in
  let post8=concat word18_span word19_span 8 in
  let post24=concat (List.nth ps 5) word25_span 24 in
  let post32=concat post8 post24 32 in
  let post64=concat (List.nth ps 4) post32 64 in
  let post84=concat post20 post64 84 in
  let post140=concat post84 (List.nth ps 6) 140 in
  let post=concat (List.nth ps 2) post140 224 in
  let input_span=add_span {kind=2;a=0xffff;b=0xffff;source_offset=c0;length_row=0;constant_offset=0;
    exact_length=4412;result_sha=String.make 32 '\000';dependent=true;value=None} in
  let tail=cspan tail_ref and sigspan=cspan sig_ref in
  let payload=concat input_span tail 35983 in
  let span_rows=Array.of_list !spans in
  let c32961=const 32961L in
  let c32993=const 32993L in
  let writes=[|(0,c0,c704,2,pre);(1,c720,c224,2,post);(2,c944,c31824,2,payload);
    (3,c32768,c161,1,sigspan);(4,c704,const 16L,3,0);(5,c32929,c32,3,1);
    (6,c32961,c32,3,2);(7,c32993,c32,3,3)|] in
  let scalar_rows=Array.of_list !scalars in
  let encode_write (ord,dst,len,kind,src)=let b=Buffer.create 32 in add_u16 b ord;add_u16 b dst;add_u16 b len;
    add_u8 b kind;add_u8 b 1;add_u16 b src;add_u16 b 0xffff;add_u8 b 0;add_u8 b 1;
    Buffer.add_string b (String.make 16 '\000');add_u16 b 0;Buffer.contents b in
  let scalar_section=String.concat "" (Array.to_list(Array.mapi encode_scalar_row scalar_rows)) in
  let span_section=String.concat "" (Array.to_list(Array.mapi encode_span_row span_rows)) in
  let zero_ranges count ranges=let b=Buffer.create 32 in Buffer.add_string b "RUNEZR01";add_u16 b count;
    List.iter(fun(o,n)->add_u32 b o;add_u32 b n)ranges;digest(Buffer.contents b) in
  let hash_rows=[|(0,2,c0,c32800,3,4,zero_ranges 1 [704,16]);(1,2,c0,c16384,4,5,zero_ranges 0 []);
    (2,2,c16384,c16384,4,5,zero_ranges 0 []);(3,2,c32768,c32,4,5,zero_ranges 0 [])|] in
  let encode_hash(id,kind,off,len,req,forbid,zd)=let b=Buffer.create 48 in add_u16 b id;add_u8 b kind;add_u8 b 4;
    add_u16 b off;add_u16 b len;add_u16 b req;add_u16 b forbid;add_u16 b id;Buffer.add_string b zd;add_u16 b 0;Buffer.contents b in
  let hash_section=String.concat ""(Array.to_list(Array.map encode_hash hash_rows)) in
  let write_section=String.concat ""(Array.to_list(Array.map encode_write writes)) in
  let intervals=[(0,0,704);(4,704,16);(1,720,224);(2,944,31824);(3,32768,161);
    (5,32929,32);(6,32961,32);(7,32993,32)] in
  let cv=Buffer.create 128 in Buffer.add_string cv "RUNECV02";add_u16 cv 8;
  List.iter(fun(ord,o,n)->add_u16 cv ord;add_u32 cv o;add_u32 cv n)intervals;
  let coverage=digest(Buffer.contents cv) in
  let verify kind cert=let b=Buffer.create 48 in add_u16 b (if kind=5 then 0 else 1);add_u8 b kind;
    add_u16 b 0xffff;add_u16 b 0xffff;add_u16 b 0xffff;Buffer.add_string b cert;Buffer.add_string b(String.make 7 '\000');Buffer.contents b in
  let fi=Buffer.create 256 in Buffer.add_string fi "RUNEFI02";Buffer.add_string fi language_sha;
  Buffer.add_string fi profile_sha;Buffer.add_string fi target_source_sha;Buffer.add_string fi target_ir_sha;
  Buffer.add_string fi target_sha;add_u32 fi 33025;Buffer.add_string fi(digest constant_bytes);
  List.iter(fun x->Buffer.add_string fi(digest x))[scalar_section;span_section;hash_section;write_section];
  Buffer.add_string fi coverage;let final_identity=digest(Buffer.contents fi) in
  let verify_section=verify 5 coverage^verify 6 final_identity in
  let total=264+String.length constant_bytes+String.length scalar_section+String.length span_section+
    String.length hash_section+String.length write_section+String.length verify_section in
  let out=Buffer.create total in Buffer.add_string out "RUNETX02";add_u16 out 2;add_u32 out total;
  List.iter(Buffer.add_string out)[language_sha;profile_sha;target_source_sha;target_ir_sha;target_sha];
  add_u32 out 33025;add_u32 out 253;add_u32 out 4412;add_u32 out(String.length constant_bytes);
  Buffer.add_string out(digest constant_bytes);Buffer.add_string out constant_bytes;
  add_u16 out(Array.length scalar_rows);Buffer.add_string out scalar_section;
  add_u16 out(Array.length span_rows);Buffer.add_string out span_section;
  add_u16 out 4;Buffer.add_string out hash_section;add_u16 out 8;Buffer.add_string out write_section;
  add_u16 out 2;Buffer.add_string out verify_section;let prefix=Buffer.contents out in
  Buffer.add_string out(digest prefix);let bytes=Buffer.contents out in
  if String.length bytes<>total then invalid_arg "RUNETX02 total";bytes

let build_authorized ~plan ~object_sha ~observation ~entry =
  let plan_sha = digest plan in
  let transducer = build ~plan_sha ~object_sha ~observation in
  let receipt =
    constructor_receipt ~plan ~object_sha ~observation ~entry ~transducer
  in
  (transducer, receipt)
