type refusal = { ordinal:int; detail:int; row:int; expected:int64; actual:int64 }
exception Refuse of refusal
let refuse ?(row=0xffff) ?(expected=0L) ?(actual=0L) ordinal detail =
  raise (Refuse {ordinal;detail;row;expected;actual})

let u8 s o = Char.code s.[o]
let u16 s o = (u8 s o lsl 8) lor u8 s (o+1)
let u32 s o =
  let v=ref 0L in for i=0 to 3 do v:=Int64.logor(Int64.shift_left !v 8)(Int64.of_int(u8 s(o+i))) done;!v
let u64 s o =
  let v=ref 0L in for i=0 to 7 do v:=Int64.logor(Int64.shift_left !v 8)(Int64.of_int(u8 s(o+i))) done;!v
let int32 s o = Int64.to_int (u32 s o)
let checked_range s o n = o>=0 && n>=0 && o<=String.length s-n
let zeros s o n = let rec loop i=i=n||(s.[o+i]='\000'&&loop(i+1)) in loop 0
let has_string s o expected = checked_range s o (String.length expected) &&
  let rec loop i=i=String.length expected||(s.[o+i]=expected.[i]&&loop(i+1)) in loop 0

(* Exact FixedStateV2 regions. *)
let state_size=4096 and scalar_values=0 and scalar_valid=512
and span_descriptors=576 and span_valid=1344 and hash_results=1392
and hash_valid=1520 and sha_base=1524 and decoder_base=1780
and traversal_base=2036 and scalar_scratch=2228 and cursor_base=2236

let bget b o=Char.code(Bytes.get b o)
let bset b o v=Bytes.set b o(Char.chr(v land 0xff))
let get16 b o=(bget b o lsl 8)lor bget b(o+1)
let set16 b o v=bset b o(v lsr 8);bset b(o+1)v
let get32 b o=let v=ref 0 in for i=0 to 3 do v:=(!v lsl 8)lor bget b(o+i)done;!v
let set32 b o v=for i=0 to 3 do bset b(o+i)(v lsr(8*(3-i)))done
let get64 b o=let v=ref 0L in for i=0 to 7 do
  v:=Int64.logor(Int64.shift_left !v 8)(Int64.of_int(bget b(o+i)))done;!v
let set64 b o v=for i=0 to 7 do bset b(o+i)
  (Int64.to_int(Int64.logand(Int64.shift_right_logical v(8*(7-i)))0xffL))done

(* SHA-256 over the fixed 256-byte state: H32, block64, ring64,
   total8/used4, digest32, round scratch. *)
let rotr x n=Int32.logor(Int32.shift_right_logical x n)(Int32.shift_left x(32-n))
let(+!)=Int32.add
let ch x y z=Int32.logxor(Int32.logand x y)(Int32.logand(Int32.lognot x)z)
let maj x y z=Int32.logxor(Int32.logxor(Int32.logand x y)(Int32.logand x z))(Int32.logand y z)
let big0 x=Int32.logxor(Int32.logxor(rotr x 2)(rotr x 13))(rotr x 22)
let big1 x=Int32.logxor(Int32.logxor(rotr x 6)(rotr x 11))(rotr x 25)
let small0 x=Int32.logxor(Int32.logxor(rotr x 7)(rotr x 18))(Int32.shift_right_logical x 3)
let small1 x=Int32.logxor(Int32.logxor(rotr x 17)(rotr x 19))(Int32.shift_right_logical x 10)
let sha_k=[|0x428a2f98l;0x71374491l;0xb5c0fbcfl;0xe9b5dba5l;0x3956c25bl;0x59f111f1l;0x923f82a4l;0xab1c5ed5l;
0xd807aa98l;0x12835b01l;0x243185bel;0x550c7dc3l;0x72be5d74l;0x80deb1fel;0x9bdc06a7l;0xc19bf174l;
0xe49b69c1l;0xefbe4786l;0x0fc19dc6l;0x240ca1ccl;0x2de92c6fl;0x4a7484aal;0x5cb0a9dcl;0x76f988dal;
0x983e5152l;0xa831c66dl;0xb00327c8l;0xbf597fc7l;0xc6e00bf3l;0xd5a79147l;0x06ca6351l;0x14292967l;
0x27b70a85l;0x2e1b2138l;0x4d2c6dfcl;0x53380d13l;0x650a7354l;0x766a0abbl;0x81c2c92el;0x92722c85l;
0xa2bfe8a1l;0xa81a664bl;0xc24b8b70l;0xc76c51a3l;0xd192e819l;0xd6990624l;0xf40e3585l;0x106aa070l;
0x19a4c116l;0x1e376c08l;0x2748774cl;0x34b0bcb5l;0x391c0cb3l;0x4ed8aa4al;0x5b9cca4fl;0x682e6ff3l;
0x748f82eel;0x78a5636fl;0x84c87814l;0x8cc70208l;0x90befffal;0xa4506cebl;0xbef9a3f7l;0xc67178f2l|]
let sha_h=sha_base and sha_block=sha_base+32 and sha_ring=sha_base+96
and sha_total=sha_base+160 and sha_used=sha_base+168 and sha_digest=sha_base+172
let i32get b o=Int32.logor(Int32.shift_left(Int32.of_int(bget b o))24)
 (Int32.logor(Int32.shift_left(Int32.of_int(bget b(o+1)))16)
 (Int32.logor(Int32.shift_left(Int32.of_int(bget b(o+2)))8)(Int32.of_int(bget b(o+3)))))
let i32set b o v=for i=0 to 3 do bset b(o+i)
 (Int32.to_int(Int32.logand(Int32.shift_right_logical v(8*(3-i)))0xffl))done
let sha_init b=
  i32set b sha_h 0x6a09e667l;i32set b(sha_h+4)0xbb67ae85l;
  i32set b(sha_h+8)0x3c6ef372l;i32set b(sha_h+12)0xa54ff53al;
  i32set b(sha_h+16)0x510e527fl;i32set b(sha_h+20)0x9b05688cl;
  i32set b(sha_h+24)0x1f83d9abl;i32set b(sha_h+28)0x5be0cd19l;
  Bytes.fill b sha_block 224 '\000';set64 b sha_total 0L;bset b sha_used 0
let sha_process b=
  for i=0 to 15 do i32set b(sha_ring+4*i)(i32get b(sha_block+4*i))done;
  let w i=i32get b(sha_ring+4*(i land 15))in
  let a=ref(i32get b sha_h)and bb=ref(i32get b(sha_h+4))and c=ref(i32get b(sha_h+8))
  and d=ref(i32get b(sha_h+12))and e=ref(i32get b(sha_h+16))and f=ref(i32get b(sha_h+20))
  and g=ref(i32get b(sha_h+24))and h=ref(i32get b(sha_h+28))in
  for i=0 to 63 do
    let wi=if i<16 then w i else let v=small1(w(i-2))+!w(i-7)+!small0(w(i-15))+!w(i-16)in
      i32set b(sha_ring+4*(i land 15))v;v in
    let t1= !h+!big1 !e+!ch !e !f !g+!sha_k.(i)+!wi and t2=big0 !a+!maj !a !bb !c in
    h:=!g;g:=!f;f:=!e;e:=!d+!t1;d:=!c;c:=!bb;bb:=!a;a:=t1+!t2
  done;
  let add o v=i32set b o(Int32.add(i32get b o)v)in
  add sha_h !a;add(sha_h+4)!bb;add(sha_h+8)!c;add(sha_h+12)!d;
  add(sha_h+16)!e;add(sha_h+20)!f;add(sha_h+24)!g;add(sha_h+28)!h
let sha_put_raw b byte=let used=bget b sha_used in bset b(sha_block+used)byte;
  if used=63 then(sha_process b;bset b sha_used 0)else bset b sha_used(used+1)
let sha_update_string b s off len=
  if not(checked_range s off len)then refuse 2 1;
  set64 b sha_total(Int64.add(get64 b sha_total)(Int64.of_int len));
  for i=0 to len-1 do sha_put_raw b(Char.code s.[off+i])done
let sha_update_bytes b s off len=
  if off<0||len<0||off>Bytes.length s-len then refuse 9 1;
  set64 b sha_total(Int64.add(get64 b sha_total)(Int64.of_int len));
  for i=0 to len-1 do sha_put_raw b(bget s(off+i))done
let sha_finish b=let bits=Int64.mul(get64 b sha_total)8L in sha_put_raw b 0x80;
  if bget b sha_used>56 then while bget b sha_used<>0 do sha_put_raw b 0 done;
  while bget b sha_used<56 do sha_put_raw b 0 done;
  for i=0 to 7 do sha_put_raw b(Int64.to_int(Int64.logand(Int64.shift_right_logical bits(8*(7-i)))0xffL))done;
  Bytes.blit b sha_h b sha_digest 32
let sha_equal_string b s off=checked_range s off 32&&
  let rec loop i=i=32||(Bytes.get b(sha_digest+i)=s.[off+i]&&loop(i+1))in loop 0
let sha_copy_result b dst=Bytes.blit b sha_digest b dst 32

(* Raw-object directory in the fixed decoder region. *)
let constants_base_slot=decoder_base and constants_length_slot=decoder_base+4
and scalar_base_slot=decoder_base+8 and scalar_count_slot=decoder_base+12
and span_base_slot=decoder_base+16 and span_count_slot=decoder_base+20
and hash_base_slot=decoder_base+24 and hash_count_slot=decoder_base+28
and write_base_slot=decoder_base+32 and write_count_slot=decoder_base+36
and verify_base_slot=decoder_base+40 and verify_count_slot=decoder_base+44
and object_sha_slot=decoder_base+48 and total_length_slot=decoder_base+52
and input_length_slot=decoder_base+56 and artifact_length_slot=decoder_base+60
and minimum_input_slot=decoder_base+64 and maximum_input_slot=decoder_base+68

type object_view={bytes:string;state:bytes}
let row_off v base width id count_slot=let n=get16 v.state count_slot in
  if id<0||id>=n then refuse 5 1;get32 v.state base+width*id
let scalar_off v id=row_off v scalar_base_slot 72 id scalar_count_slot
let span_off v id=row_off v span_base_slot 56 id span_count_slot
let hash_off v id=row_off v hash_base_slot 48 id hash_count_slot
let write_off v id=row_off v write_base_slot 32 id write_count_slot
let verify_off v id=row_off v verify_base_slot 48 id verify_count_slot
let digest_slice state bytes off len=sha_init state;sha_update_string state bytes off len;sha_finish state

let decode bytes=
  let state=Bytes.make state_size '\000' in let view={bytes;state}in
  try
    if String.length bytes<264||not(has_string bytes 0 "RUNETX02")then refuse 2 1;
    if u16 bytes 8<>2 then refuse 3 1;
    let total=int32 bytes 10 in
    if total<>String.length bytes||total>43_353 then refuse 2 2;
    digest_slice state bytes 0(total-32);
    if not(sha_equal_string state bytes(total-32))then refuse 2 3;
    let artifact=int32 bytes 174 and minimum=int32 bytes 178
    and maximum=int32 bytes 182 and c=int32 bytes 186 in
    if artifact<>33_025||minimum<>253||maximum<>4_412||c<0||c>33_025 then refuse 5 2;
    if not(checked_range bytes 222 c)then refuse 2 1;
    digest_slice state bytes 222 c;if not(sha_equal_string state bytes 190)then refuse 2 3;
    set32 state constants_base_slot 222;set32 state constants_length_slot c;
    set32 state artifact_length_slot artifact;set32 state minimum_input_slot minimum;
    set32 state maximum_input_slot maximum;
    let cursor=ref(222+c)in
    let count cap count_slot base_slot=if not(checked_range bytes !cursor 2)then refuse 2 1;
      let n=u16 bytes !cursor in cursor:=!cursor+2;if n<1||n>cap then refuse 5 1;
      set16 state count_slot n;set32 state base_slot !cursor;n in
    let ns=count 50 scalar_count_slot scalar_base_slot in if ns<>50 then refuse 5 1;
    for id=0 to ns-1 do let o= !cursor in cursor:=o+72;
      if not(checked_range bytes o 72)||u16 bytes o<>id||not(zeros bytes(o+32)40)
      then refuse ~row:id 5 4 done;
    let np=count 48 span_count_slot span_base_slot in
    for id=0 to np-1 do let o= !cursor in cursor:=o+56;
      if not(checked_range bytes o 56)||u16 bytes o<>id||not(zeros bytes(o+52)4)
      then refuse ~row:id 5 4 done;
    let nh=count 4 hash_count_slot hash_base_slot in if nh<>4 then refuse 5 1;
    for id=0 to nh-1 do let o= !cursor in cursor:=o+48;
      if not(checked_range bytes o 48)||u16 bytes o<>id||u16 bytes(o+12)<>id||u16 bytes(o+46)<>0
      then refuse ~row:id 5 4 done;
    let nw=count 64 write_count_slot write_base_slot in
    for id=0 to nw-1 do let o= !cursor in cursor:=o+32;
      if not(checked_range bytes o 32)||u16 bytes o<>id||u16 bytes(o+10)<>0xffff
      ||u8 bytes(o+12)<>0||u8 bytes(o+13)<>1||u16 bytes(o+30)<>0
      then refuse ~row:id 5 4 done;
    let nv=count 32 verify_count_slot verify_base_slot in
    for id=0 to nv-1 do let o= !cursor in cursor:=o+48;
      if not(checked_range bytes o 48)||u16 bytes o<>id||not(zeros bytes(o+41)7)
      then refuse ~row:id 5 4 done;
    if !cursor+32<>total then refuse 2 2;
    set32 state object_sha_slot !cursor;set32 state total_length_slot total;view
  with Invalid_argument _|Failure _->refuse 2 1

let width=function 1->64|2->32|3->16|4->8|_->refuse 5 2
let max_for_width=function 64->Int64.minus_one|n->Int64.sub(Int64.shift_left 1L n)1L
let checked_add a b=if Int64.compare a(Int64.sub Int64.max_int b)>0 then refuse 6 2 else Int64.add a b
let checked_mul a b=if a<>0L&&Int64.compare b(Int64.div Int64.max_int a)>0 then refuse 6 2 else Int64.mul a b
let scalar_value state id=if id<0||id>=get16 state scalar_count_slot||bget state(scalar_valid+id)=0
  then refuse 5 1;get64 state(scalar_values+8*id)
let int_of_scalar state id=let v=scalar_value state id in
  if v<0L||Int64.compare v(Int64.of_int max_int)>0 then refuse 6 2;Int64.to_int v

let evaluate_scalars v input_length=
  let state=v.state and bytes=v.bytes and count=get16 v.state scalar_count_slot in
  for id=0 to count-1 do let o=scalar_off v id in
    let typ=u8 bytes(o+2)and kind=u8 bytes(o+3)and left=u16 bytes(o+4)
    and right=u16 bytes(o+6)and literal=u64 bytes(o+8)
    and minimum=u64 bytes(o+16)and maximum=u64 bytes(o+24)in
    let prior x=if x>=id then refuse ~row:id 5 1 else scalar_value state x in
    let binary f=if left=0xffff||right=0xffff||literal<>0L then refuse ~row:id 5 4;
      f(prior left)(prior right)in
    let value=match kind with
    |1->if left<>0xffff||right<>0xffff then refuse ~row:id 5 4;literal
    |2->if left<>0xffff||right<>0xffff||literal<>0L then refuse ~row:id 5 4;Int64.of_int input_length
    |3->binary checked_add
    |4->binary(fun a b->if Int64.compare a b<0 then refuse ~row:id 6 1 else Int64.sub a b)
    |5->binary checked_mul
    |6->binary(fun a b->if b=0L then refuse ~row:id 6 3 else Int64.div a b)
    |7->binary(fun a b->if b=0L then refuse ~row:id 6 4 else Int64.rem a b)
    |8->binary Int64.logand
    |9->binary(fun a b->let w=width typ and n=Int64.to_int b in
      if n<0||n>=w then refuse ~row:id 6 5;Int64.shift_left a n)
    |10->binary(fun a b->let w=width typ and n=Int64.to_int b in
      if n<0||n>=w then refuse ~row:id 6 5;Int64.shift_right_logical a n)
    |11->binary Int64.logor|_->refuse ~row:id 5 2 in
    let w=width typ in if w<64&&Int64.compare value(max_for_width w)>0 then refuse ~row:id 6 2;
    if Int64.compare value minimum<0||Int64.compare value maximum>0 then refuse ~row:id 6 2;
    set64 state(scalar_values+8*id)value;bset state(scalar_valid+id)1
  done

let descriptor_off id=span_descriptors+16*id
let descriptor_length state id=if id<0||id>=get16 state span_count_slot||bget state(span_valid+id)=0
  then refuse 5 3;get32 state(descriptor_off id+8)
let compile_spans v=
  let state=v.state and bytes=v.bytes and count=get16 v.state span_count_slot in
  for id=0 to count-1 do let o=span_off v id in
    let kind=u8 bytes(o+2)and a=u16 bytes(o+4)and b=u16 bytes(o+6)
    and source_offset=u16 bytes(o+8)and length_row=u16 bytes(o+10)
    and constant_offset=int32 bytes(o+12)and exact_length=int32 bytes(o+16)in
    let declared=int_of_scalar state length_row in
    let length=if kind=5 then begin if a>=id||b>=id then refuse ~row:id 5 1;
      let left=descriptor_length state a and right=descriptor_length state b in
      if left>max_int-right then refuse ~row:id 6 2;left+right end else declared in
    if length<0||length>exact_length then refuse ~row:id 9 4;
    let d=descriptor_off id in bset state d kind;bset state(d+1)0;
    (match kind with
    |1->set16 state(d+2)0xffff;set32 state(d+4)constant_offset
    |2->set16 state(d+2)0xffff;set32 state(d+4)(int_of_scalar state source_offset)
    |3|4->set16 state(d+2)a;set32 state(d+4)0
    |5->set16 state(d+2)a;set32 state(d+4)b
    |_->refuse ~row:id 5 2);
    set32 state(d+8)length;set16 state(d+12)0;set16 state(d+14)0;bset state(span_valid+id)1
  done

let encode_scalar_into v id little=
  let o=scalar_off v id in let n=width(u8 v.bytes(o+2))/8 and value=scalar_value v.state id in
  for i=0 to n-1 do let shift=if little then i*8 else(n-1-i)*8 in
    bset v.state(scalar_scratch+i)
      (Int64.to_int(Int64.logand(Int64.shift_right_logical value shift)0xffL))done;n

let blit_span v input id requested output destination=
  let state=v.state and bytes=v.bytes in
  if requested<0||requested>descriptor_length state id then refuse ~row:id 9 4;
  let depth=ref 1 and cursor=ref destination and remaining=ref requested in
  let frame_set index span selector=let o=traversal_base+4*index in
    set16 state o span;bset state(o+2)selector;bset state(o+3)0 in
  frame_set 0 id 0;
  while !depth>0&& !remaining>0 do
    let frame=traversal_base+4*(!depth-1)in let current=get16 state frame
    and selector=bget state(frame+2)in
    if current>=get16 state span_count_slot||bget state(span_valid+current)=0 then refuse 5 3;
    let d=descriptor_off current in let kind=bget state d and total=get32 state(d+8)in
    match kind with
    |1->decr depth;let count=min !remaining total and source=get32 state(d+4)in
      let c=get32 state constants_length_slot in if source<0||source>c-count then refuse ~row:current 9 2;
      Bytes.blit_string bytes(get32 state constants_base_slot+source)output !cursor count;
      cursor:=!cursor+count;remaining:=!remaining-count
    |2->decr depth;let count=min !remaining total and source=get32 state(d+4)in
      if source<0||source>String.length input-count then refuse ~row:current 9 1;
      Bytes.blit_string input source output !cursor count;cursor:=!cursor+count;remaining:=!remaining-count
    |3|4->decr depth;let n=encode_scalar_into v(get16 state(d+2))(kind=3)in
      if n<>total then refuse ~row:current 9 3;let count=min !remaining total in
      Bytes.blit state scalar_scratch output !cursor count;cursor:=!cursor+count;remaining:=!remaining-count
    |5->if selector>=2 then decr depth else begin let child=if selector=0 then get16 state(d+2)else get32 state(d+4)in
      bset state(frame+2)(selector+1);if !depth>=48 then refuse ~row:current 9 5;
      frame_set !depth child 0;incr depth end
    |_->refuse ~row:current 5 2
  done;
  if !remaining<>0|| !cursor<>destination+requested then refuse ~row:id 9 5

(* Constant-memory replacement for the authored bitmap.  The admitted rows
   are checked pairwise for overlap and their exact lengths must sum to the
   complete image. *)
let validate_coverage v=
  let state=v.state and bytes=v.bytes and count=get16 v.state write_count_slot
  and artifact=get32 v.state artifact_length_slot in let sum=ref 0 in
  for id=0 to count-1 do let o=write_off v id in
    let offset=int_of_scalar state(u16 bytes(o+2))and length=int_of_scalar state(u16 bytes(o+4))in
    if offset<0||length<0||offset>artifact-length then refuse ~row:id 9 1;
    if !sum>max_int-length then refuse ~row:id 6 2;sum:=!sum+length;
    for prior=0 to id-1 do let p=write_off v prior in
      let po=int_of_scalar state(u16 bytes(p+2))and pl=int_of_scalar state(u16 bytes(p+4))in
      if offset<po+pl&&po<offset+length then refuse ~row:id 11 1 done
  done;
  if !sum<>artifact then refuse ~expected:(Int64.of_int artifact)~actual:(Int64.of_int !sum)11 2

let execute object_bytes input=
  let v=decode object_bytes in let state=v.state and bytes=v.bytes and s=String.length input in
  set32 state input_length_slot s;let minimum=get32 state minimum_input_slot
  and maximum=get32 state maximum_input_slot in
  if s<minimum then refuse ~expected:(Int64.of_int minimum)~actual:(Int64.of_int s)4 1;
  if s>maximum then refuse ~expected:(Int64.of_int maximum)~actual:(Int64.of_int s)4 2;
  evaluate_scalars v s;compile_spans v;validate_coverage v;
  let artifact=get32 state artifact_length_slot in let output=Bytes.make artifact '\000' in
  let check_range offset length=if offset<0||length<0||offset>artifact-length then refuse 9 1 in
  let run_hash id=let o=hash_off v id in let source_kind=u8 bytes(o+2)
    and offset=int_of_scalar state(u16 bytes(o+4))and length=int_of_scalar state(u16 bytes(o+6))
    and result_id=u16 bytes(o+12)in sha_init state;
    (match source_kind with
    |1->sha_update_string state input offset length
    |2->check_range offset length;sha_update_bytes state output offset length
    |_->refuse ~row:id 5 2);
    sha_finish state;sha_copy_result state(hash_results+32*result_id);bset state(hash_valid+result_id)1 in
  let write_count=get16 state write_count_slot and hash_count=get16 state hash_count_slot
  and authored=ref 0 in
  for id=0 to write_count-1 do
    for hash_id=0 to hash_count-1 do let h=hash_off v hash_id in
      if bget state(hash_valid+hash_id)=0&&u16 bytes(h+10)=id then run_hash hash_id done;
    let o=write_off v id in let offset=int_of_scalar state(u16 bytes(o+2))
    and length=int_of_scalar state(u16 bytes(o+4))and source_kind=u8 bytes(o+6)
    and source_id=u16 bytes(o+8)in check_range offset length;
    (match source_kind with
    |1|2->blit_span v input source_id length output offset
    |3->if source_id>=4||bget state(hash_valid+source_id)=0 then refuse ~row:id 10 3;
      if length>32 then refuse ~row:id 9 4;Bytes.blit state(hash_results+32*source_id)output offset length
    |_->refuse ~row:id 5 3);
    authored:=!authored+length;set64 state(cursor_base+32)(Int64.of_int !authored)
  done;
  for id=0 to hash_count-1 do if bget state(hash_valid+id)=0 then run_hash id done;
  if !authored<>artifact then refuse ~expected:(Int64.of_int artifact)~actual:(Int64.of_int !authored)11 2;
  Bytes.unsafe_to_string output
