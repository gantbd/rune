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
and barrier_base=2292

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

let decode_with_state state bytes=
  let view={bytes;state}in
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

let execute_view v input=
  let state=v.state and bytes=v.bytes and s=String.length input in
  let phase n=let prior=get32 state(barrier_base+4)in set32 state(barrier_base+4)(prior+n)in
  phase 1;
  set32 state input_length_slot s;let minimum=get32 state minimum_input_slot
  and maximum=get32 state maximum_input_slot in
  if s<minimum then refuse ~expected:(Int64.of_int minimum)~actual:(Int64.of_int s)4 1;
  if s>maximum then refuse ~expected:(Int64.of_int maximum)~actual:(Int64.of_int s)4 2;
  digest_slice state input 0 s;set64 state(cursor_base+48)(Int64.of_int s);phase 1;
  evaluate_scalars v s;phase 1;compile_spans v;phase 1;validate_coverage v;phase 2;
  let artifact=get32 state artifact_length_slot in bset state barrier_base 1;phase 2;
  let output=Bytes.make artifact '\000' in
  let check_range offset length=if offset<0||length<0||offset>artifact-length then refuse 9 1 in
  let run_hash id=let o=hash_off v id in let source_kind=u8 bytes(o+2)
    and offset=int_of_scalar state(u16 bytes(o+4))and length=int_of_scalar state(u16 bytes(o+6))
    and result_id=u16 bytes(o+12)in sha_init state;
    (match source_kind with
    |1->sha_update_string state input offset length
    |2->check_range offset length;sha_update_bytes state output offset length
    |_->refuse ~row:id 5 2);
    sha_finish state;sha_copy_result state(hash_results+32*result_id);bset state(hash_valid+result_id)1;phase 2;
    set64 state(cursor_base+40)(Int64.add(get64 state(cursor_base+40))(Int64.of_int length))in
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
    authored:=!authored+length;set64 state(cursor_base+32)(Int64.of_int !authored);phase 1
  done;
  for id=0 to hash_count-1 do if bget state(hash_valid+id)=0 then run_hash id done;
  if !authored<>artifact then refuse ~expected:(Int64.of_int artifact)~actual:(Int64.of_int !authored)11 2;
  phase 8;
  if get32 state(barrier_base+4)<>32 then refuse ~expected:32L
    ~actual:(Int64.of_int(get32 state(barrier_base+4)))13 3;
  Bytes.unsafe_to_string output

let same_slice a ao b bo n =
  checked_range a ao n && checked_range b bo n &&
  let rec loop i = i=n || (a.[ao+i]=b.[bo+i] && loop(i+1)) in loop 0
let zero_slice s o n = checked_range s o n && zeros s o n
let sha_update_u8 st v = sha_put_raw st v;set64 st sha_total(Int64.add(get64 st sha_total)1L)
let sha_update_u16 st v = sha_update_u8 st(v lsr 8);sha_update_u8 st v
let sha_update_u32 st v = for n=3 downto 0 do sha_update_u8 st(v lsr(8*n))done

let validate_total_admission v =
  let st=v.state and s=v.bytes in
  let c=get32 st constants_length_slot and ns=get16 st scalar_count_slot
  and np=get16 st span_count_slot and nh=get16 st hash_count_slot
  and nw=get16 st write_count_slot and nv=get16 st verify_count_slot in
  if c<>32636||ns<>50||np<>28||nh<>4||nw<>8||nv<>2 then refuse 5 5;
  (* Scalar kind, sentinel, dependency, range and unused-field totality. *)
  for id=0 to ns-1 do let o=scalar_off v id in let typ=u8 s(o+2)and kind=u8 s(o+3)
    and left=u16 s(o+4)and right=u16 s(o+6)and literal=u64 s(o+8)
    and minimum=u64 s(o+16)and maximum=u64 s(o+24)in
    if typ<1||typ>4||kind<1||kind>11||Int64.compare minimum maximum>0
       ||not(zero_slice s(o+32)40)then refuse ~row:id 5 2;
    if kind=1 then (if left<>0xffff||right<>0xffff then refuse ~row:id 5 4)
    else if kind=2 then (if left<>0xffff||right<>0xffff||literal<>0L then refuse ~row:id 5 4)
    else if left>=id||right>=id||literal<>0L then refuse ~row:id 5 1
  done;
  (* Span namespaces and exact unused-field laws. *)
  for id=0 to np-1 do let o=span_off v id in let kind=u8 s(o+2)and deps=u8 s(o+3)
    and a=u16 s(o+4)and b=u16 s(o+6)and source=u16 s(o+8)
    and lenrow=u16 s(o+10)and coff=int32 s(o+12)and exact=int32 s(o+16)in
    if lenrow>=ns||exact<0||not(zero_slice s(o+52)4)then refuse ~row:id 5 1;
    (match kind with
    |1->if deps<>0||a<>0xffff||b<>0xffff||source<>0xffff||coff<0||coff>c-exact
       then refuse ~row:id 5 4
    |2->if deps<>0||a<>0xffff||b<>0xffff||source>=ns||coff<>0||not(zero_slice s(o+20)32)
       then refuse ~row:id 5 4
    |3|4->if deps<>1||a>=ns||b<>0xffff||source<>0xffff||coff<>0
       then refuse ~row:id 5 4
    |5->if deps<>2||a>=id||b>=id||source<>0xffff||coff<>0
       then refuse ~row:id 5 1
    |_->refuse ~row:id 5 2)
  done;
  (* Hash namespace, barrier and sentinel laws. *)
  for id=0 to nh-1 do let o=hash_off v id in let kind=u8 s(o+2)and deps=u8 s(o+3)
    and off=u16 s(o+4)and len=u16 s(o+6)and req=u16 s(o+8)
    and forbid=u16 s(o+10)and result=u16 s(o+12)in
    if result<>id||off>=ns||len>=ns||u16 s(o+46)<>0 then refuse ~row:id 5 3;
    if kind=1 then begin
      if deps<>2||req<>0xffff||forbid<>0xffff||not(zero_slice s(o+14)32)then refuse ~row:id 5 4
    end else if kind=2 then begin
      if deps<>4||forbid>=nw||not(req=0xffff&&forbid=0||req<nw&&forbid=req+1)
      then refuse ~row:id 10 1
    end else refuse ~row:id 5 2
  done;
  (* Write namespace and source separation. *)
  for id=0 to nw-1 do let o=write_off v id in let dst=u16 s(o+2)and len=u16 s(o+4)
    and kind=u8 s(o+6)and phase=u8 s(o+7)and source=u16 s(o+8)in
    if dst>=ns||len>=ns||phase<1||phase>8||u16 s(o+10)<>0xffff
       ||u8 s(o+12)<>0||u8 s(o+13)<>1||not(zero_slice s(o+14)16)||u16 s(o+30)<>0
    then refuse ~row:id 5 4;
    if kind=1 then begin if source>=np||u8 s(span_off v source+2)<>1 then refuse ~row:id 5 3 end
    else if kind=2 then begin if source>=np||u8 s(span_off v source+2)=1 then refuse ~row:id 5 3 end
    else if kind=3 then begin if source>=nh then refuse ~row:id 5 3 end
    else refuse ~row:id 5 2
  done;
  (* Verify rows are the two admission certificates and never runtime work. *)
  for id=0 to nv-1 do let o=verify_off v id in
    if u8 s(o+2)<>(if id=0 then 5 else 6)||u16 s(o+3)<>0xffff
       ||u16 s(o+5)<>0xffff||u16 s(o+7)<>0xffff||not(zero_slice s(o+41)7)
    then refuse ~row:id 5 5
  done

(* Validate the executable family through its typed rows and certificates.
   This is deliberately independent of the profile-specific constructor. *)
let validate_family_certificates v =
  let st=v.state and s=v.bytes in
  let ns=get16 st scalar_count_slot and np=get16 st span_count_slot
  and nh=get16 st hash_count_slot and nw=get16 st write_count_slot in
  let static_scalar id=if id<0||id>=ns||bget st(scalar_valid+id)<>1 then refuse ~row:id 5 1
    else let value=get64 st(scalar_values+8*id)in
      if value<0L||Int64.compare value(Int64.of_int max_int)>0 then refuse ~row:id 6 2;
      Int64.to_int value in
  (* scalar_valid=1 is input-independent, 2 is input-dependent. *)
  for id=0 to ns-1 do
    let o=scalar_off v id and kind=u8 s(scalar_off v id+3) in
    let left=u16 s(o+4) and right=u16 s(o+6) and literal=u64 s(o+8) in
    let dynamic x=x<>0xffff&&bget st(scalar_valid+x)=2 in
    if kind=2||dynamic left||dynamic right then bset st(scalar_valid+id)2
    else begin
      let prior x=if x>=id||bget st(scalar_valid+x)<>1 then refuse ~row:id 5 1
        else get64 st(scalar_values+8*x) in
      let binary f=if left=0xffff||right=0xffff then refuse ~row:id 5 4
        else f(prior left)(prior right) in
      let value=match kind with
      |1->literal |3->binary checked_add
      |4->binary(fun a b->if Int64.compare a b<0 then refuse ~row:id 6 1 else Int64.sub a b)
      |5->binary checked_mul
      |6->binary(fun a b->if b=0L then refuse ~row:id 6 3 else Int64.div a b)
      |7->binary(fun a b->if b=0L then refuse ~row:id 6 4 else Int64.rem a b)
      |8->binary Int64.logand
      |9->binary(fun a b->let w=width(u8 s(o+2))and n=Int64.to_int b in
        if n<0||n>=w then refuse ~row:id 6 5;Int64.shift_left a n)
      |10->binary(fun a b->let w=width(u8 s(o+2))and n=Int64.to_int b in
        if n<0||n>=w then refuse ~row:id 6 5;Int64.shift_right_logical a n)
      |11->binary Int64.logor|_->refuse ~row:id 5 2 in
      set64 st(scalar_values+8*id)value;bset st(scalar_valid+id)1
    end
  done;
  (* Compile only certificate metadata. span_valid=1 is static, 2 dynamic. *)
  for id=0 to np-1 do
    let o=span_off v id and kind=u8 s(span_off v id+2) in
    let a=u16 s(o+4)and b=u16 s(o+6)and source=u16 s(o+8)
    and length_row=u16 s(o+10)and constant_offset=int32 s(o+12)
    and exact_length=int32 s(o+16) in
    let dynamic=match kind with
    |1->false|2->true|3|4->true
    |5->bget st(span_valid+a)=2||bget st(span_valid+b)=2
    |_->refuse ~row:id 5 2 in
    let length=if kind=5 then get32 st(descriptor_off a+8)+get32 st(descriptor_off b+8)
      else if bget st(scalar_valid+length_row)=1 then Int64.to_int(get64 st(scalar_values+8*length_row))
      else exact_length in
    if length<0||length>exact_length then refuse ~row:id 5 5;
    let d=descriptor_off id in bset st d kind;
    (match kind with
    |1->set16 st(d+2)0xffff;set32 st(d+4)constant_offset
    |2->set16 st(d+2)0xffff;set32 st(d+4)source
    |3|4->set16 st(d+2)a;set32 st(d+4)0
    |5->set16 st(d+2)a;set32 st(d+4)b|_->());
    set32 st(d+8)length;bset st(span_valid+id)(if dynamic then 2 else 1)
  done;
  let hash_static_span root =
    sha_init st;let depth=ref 1 in
    let frame_set index span selector=let o=traversal_base+4*index in
      set16 st o span;bset st(o+2)selector;bset st(o+3)0 in
    frame_set 0 root 0;
    while !depth>0 do
      let frame=traversal_base+4*(!depth-1) in
      let id=get16 st frame and selector=bget st(frame+2) in
      if id>=np||bget st(span_valid+id)<>1 then refuse ~row:id 5 5;
      let d=descriptor_off id and kind=bget st(descriptor_off id) in
      (match kind with
      |1->decr depth;sha_update_string st s
          (get32 st constants_base_slot+get32 st(d+4))(get32 st(d+8))
      |3|4->decr depth;let n=encode_scalar_into v(get16 st(d+2))(kind=3)in
        sha_update_bytes st st scalar_scratch n
      |5->if selector=2 then decr depth else begin
          let child=if selector=0 then get16 st(d+2)else get32 st(d+4)in
          bset st(frame+2)(selector+1);if !depth>=48 then refuse ~row:id 9 5;
          frame_set !depth child 0;incr depth end
      |_->refuse ~row:id 5 5)
    done;sha_finish st
  in
  for id=0 to np-1 do let o=span_off v id in
    if bget st(span_valid+id)=2 then begin
      if not(zero_slice s(o+20)32)then refuse ~row:id 5 5
    end else begin hash_static_span id;
      if not(sha_equal_string st s(o+20))then refuse ~row:id 5 5 end
  done;
  (* Zero-range certificates are derived from the typed write intervals that
     are still unauthored at each hash barrier. *)
  for hid=0 to nh-1 do let h=hash_off v hid in
    let hoff=static_scalar(u16 s(h+4))and hlen=static_scalar(u16 s(h+6))
    and forbid=u16 s(h+10)in
    sha_init st;sha_update_string st "RUNEZR01" 0 8;
    let count=ref 0 in
    if forbid<>0xffff then for wid=forbid to nw-1 do let w=write_off v wid in
      let wo=static_scalar(u16 s(w+2))and wl=static_scalar(u16 s(w+4))in
      let lo=max hoff wo and hi=min(hoff+hlen)(wo+wl)in if lo<hi then incr count done;
    sha_update_u16 st !count;
    if forbid<>0xffff then for wid=forbid to nw-1 do let w=write_off v wid in
      let wo=static_scalar(u16 s(w+2))and wl=static_scalar(u16 s(w+4))in
      let lo=max hoff wo and hi=min(hoff+hlen)(wo+wl)in if lo<hi then begin
        sha_update_u32 st lo;sha_update_u32 st(hi-lo)end done;
    sha_finish st;if not(sha_equal_string st s(h+14))then refuse ~row:hid 5 5
  done;
  Bytes.fill st scalar_values 576 '\000';Bytes.fill st span_descriptors 816 '\000';
  Bytes.fill st traversal_base 256 '\000'

let constant_scalar v id =
  let o=scalar_off v id in let literal=u64 v.bytes(o+8)in
  if u8 v.bytes(o+3)<>1||u16 v.bytes(o+4)<>0xffff||u16 v.bytes(o+6)<>0xffff
     ||u64 v.bytes(o+16)<>literal||u64 v.bytes(o+24)<>literal
  then refuse ~row:id 12 3;
  if literal<0L||Int64.compare literal(Int64.of_int max_int)>0 then refuse ~row:id 6 2;
  Int64.to_int literal

let validate_coverage_certificate v =
  let st=v.state and s=v.bytes and nw=get16 v.state write_count_slot in
  sha_init st;sha_update_string st "RUNECV02" 0 8;sha_update_u16 st nw;
  let prior_dest=ref(-1)and prior_id=ref(-1)and cursor=ref 0 in
  for _rank=0 to nw-1 do
    let best=ref(-1)and best_dest=ref max_int in
    for id=0 to nw-1 do let o=write_off v id in let dest=constant_scalar v(u16 s(o+2))in
      if(dest> !prior_dest||dest= !prior_dest&&id> !prior_id)
        &&(dest< !best_dest||dest= !best_dest&&id< !best)
      then(best:=id;best_dest:=dest)done;
    if !best<0 then refuse 12 2;
    let o=write_off v !best in let length=constant_scalar v(u16 s(o+4))in
    if !best_dest<> !cursor||length<0|| !best_dest>33025-length then refuse ~row:!best 12 2;
    sha_update_u16 st !best;sha_update_u32 st !best_dest;sha_update_u32 st length;
    cursor:=!best_dest+length;prior_dest:=!best_dest;prior_id:=!best
  done;
  if !cursor<>33025 then refuse 12 2;
  sha_finish st;
  let cert=verify_off v 0+9 in if not(sha_equal_string st s cert)then refuse ~row:0 12 1;
  Bytes.blit st sha_digest st traversal_base 32

let validate_final_identity v =
  let st=v.state and s=v.bytes in
  let section base count width slot =
    digest_slice st s (get32 st base) (width*get16 st count);Bytes.blit st sha_digest st slot 32 in
  section scalar_base_slot scalar_count_slot 72 hash_results;
  section span_base_slot span_count_slot 56 (hash_results+32);
  section hash_base_slot hash_count_slot 48 (hash_results+64);
  section write_base_slot write_count_slot 32 (hash_results+96);
  sha_init st;sha_update_string st "RUNEFI02" 0 8;
  sha_update_string st s 14 160;sha_update_u32 st(get32 st artifact_length_slot);
  sha_update_string st s 190 32;
  sha_update_bytes st st hash_results 128;sha_update_bytes st st traversal_base 32;
  sha_finish st;
  if not(sha_equal_string st s(verify_off v 1+9))then refuse ~row:1 13 1

let digest = Finite_input_sha256.digest
let zero32 = String.make 32 '\000'
let executor_authority =
  match Byte_chunk_materialize_v4.of_hex
    "b5bf042a1d3a18b957d21de0bce7a212e32f76cbbe63acd680fd8ae67ec32cf2" with
  | Ok value when String.length value=32 -> value
  | _ -> failwith "executor authority"

type lineage = { plan_sha:string; neutral_sha:string; input_sha:string;
  target_sha:string; profile_sha:string; codec_sha:string; entry_sha:string;
  plan_length:int; input_length:int }

let validate_lineage state meter ~plan ~receipt ~object_bytes ~input =
  meter:=Int64.add !meter(Int64.of_int(min 274(String.length receipt)));
  if String.length receipt<>274||not(has_string receipt 0 "RUNEXC01")||u16 receipt 8<>1
  then refuse 1 1;
  meter:=Int64.add !meter 242L;
  digest_slice state receipt 0 242;if not(sha_equal_string state receipt 242)then refuse 1 2;
  let f=String.length plan and s=String.length input in
  meter:=Int64.add !meter(Int64.of_int f);
  if f<531||f>4753||not(has_string plan 0 "RUNEBNP2")||u16 plan 8<>2||u8 plan 10<>0
  then refuse 1 2;
  let entry_length=u16 plan 203 in let payload_length_offset=205+entry_length in
  if entry_length<1||entry_length>64||payload_length_offset+36>f then refuse 1 2;
  let payload_length=int32 plan payload_length_offset and payload_digest=payload_length_offset+4 in
  let payload=payload_digest+32 in
  if payload_length<289||payload_length>4448||payload+payload_length<>f then refuse 1 2;
  digest_slice state plan payload payload_length;
  if not(sha_equal_string state plan payload_digest)then refuse 1 2;
  meter:=Int64.add !meter(Int64.of_int f);
  digest_slice state plan 0 f;
  let observed=int32 plan payload in
  if observed<>s||observed<253||observed>4412||observed+36<>payload_length
     ||not(same_slice plan(payload+36)input 0 s) then refuse 1 2;
  let plan_sha=Bytes.sub_string state sha_digest 32 in
  meter:=Int64.add !meter(Int64.of_int s);
  digest_slice state input 0 s;let input_sha=Bytes.sub_string state sha_digest 32 in
  digest_slice state plan 205 entry_length;let entry_sha=Bytes.sub_string state sha_digest 32 in
  digest_slice state object_bytes 0(String.length object_bytes);
  let object_digest=Bytes.sub_string state sha_digest 32 in
  meter:=Int64.add !meter 224L;
  let field off value=if not(same_slice receipt off value 0 32)then refuse 1 2 in
  if int32 receipt 10<>f||int32 receipt 78<>s then refuse 1 2;
  field 14 plan_sha;field 46(String.sub plan 11 32);field 82 input_sha;field 114 entry_sha;
  field 146(String.sub plan 139 32);field 178(String.sub plan 43 32);field 210 object_digest;
  meter:=Int64.add !meter 12L;
  if not(same_slice plan 43 plan 107 32)then refuse 1 2;
  {plan_sha;neutral_sha=String.sub plan 11 32;input_sha;
   target_sha=String.sub plan 139 32;profile_sha=String.sub plan 43 32;
   codec_sha=String.sub plan 171 32;entry_sha;plan_length=f;input_length=s}

let validate_lineage_object line v =
  let s=v.bytes and base=get32 v.state constants_base_slot in
  if not(same_slice s 46 line.profile_sha 0 32)
     ||not(same_slice s 78 line.codec_sha 0 32)
     ||not(same_slice s 142 line.target_sha 0 32)then refuse 1 2;
  (* Canonical RuntimeTail binds P and O without reconstructing target bytes. *)
  let tail=base+904 in
  if not(has_string s tail "RUNENR01")||u16 s(tail+8)<>1
     ||not(same_slice s(tail+10)line.plan_sha 0 32)
     ||not(same_slice s(tail+42)line.target_sha 0 32)
     ||not(has_string s(tail+80)"RUNENL01")||u16 s(tail+88)<>1
     ||not(same_slice s(tail+90)line.plan_sha 0 32)
     ||not(same_slice s(tail+122)line.target_sha 0 32)
     ||not(same_slice s(tail+154)line.neutral_sha 0 32)
  then refuse 1 2

let put_string b o s=Bytes.blit_string s 0 b o(String.length s)
let put_u16 b o v=bset b o(v lsr 8);bset b(o+1)v
let put_u32 b o v=for n=0 to 3 do bset b(o+n)(v lsr(8*(3-n)))done
let put_u64 b o v=for n=0 to 7 do bset b(o+n)
  (Int64.to_int(Int64.logand(Int64.shift_right_logical v(8*(7-n)))0xffL))done

let write_runexe state substrate ~outcome ~ordinal ~detail ~phase ~object_sha ~input_sha
    ~input_length ~output_length ~row ~work ~memory ~expected ~actual ~status =
  Bytes.fill substrate 0 224 '\000';put_string substrate 0 "RUNEXE01";put_u16 substrate 8 1;
  bset substrate 10 outcome;bset substrate 11 ordinal;put_u16 substrate 12 detail;
  put_u16 substrate 14 phase;put_string substrate 16 object_sha;put_string substrate 48 input_sha;
  put_string substrate 80 zero32;put_u32 substrate 112 input_length;put_u32 substrate 116 output_length;
  put_u16 substrate 120 row;put_u16 substrate 122 0;put_u64 substrate 124 work;
  put_u64 substrate 132 memory;put_u64 substrate 140 expected;put_u64 substrate 148 actual;
  put_u32 substrate 156 status;put_string substrate 160 executor_authority;
  sha_init state;sha_update_bytes state substrate 0 192;sha_finish state;
  Bytes.blit state sha_digest substrate 192 32

let write_runetc substrate line ~image_sha ~result ~ordinal ~detail ~status ~work ~memory =
  let o=224 in Bytes.fill substrate o 129 '\000';put_string substrate o "RUNETC02";
  put_u16 substrate(o+8)2;bset substrate(o+10)result;put_u16 substrate(o+11)ordinal;
  put_u16 substrate(o+13)detail;put_u16 substrate(o+15)status;
  put_string substrate(o+17)line.codec_sha;put_string substrate(o+49)line.plan_sha;
  put_string substrate(o+81)image_sha;put_u64 substrate(o+113)work;put_u64 substrate(o+121)memory

let public_refusal ordinal detail =
  let within maximum value=value>=1&&value<=maximum in
  match ordinal with
  |1 when within 2 detail->Some(1,detail)
  |2 when within 4 detail->Some(2,detail)
  |3 when within 2 detail->Some(2,detail+4)
  |4 when within 2 detail->Some(2,detail+6)
  |5 when within 5 detail->Some(2,detail+8)
  |6 when within 5 detail->Some(3,detail)
  |7 when detail=1->Some(4,1)|8 when detail=1->Some(5,1)
  |9 when within 5 detail->Some(6,detail)
  |10 when within 3 detail->Some(6,detail+5)
  |11 when within 5 detail->Some(6,detail+8)
  |12 when within 3 detail->Some(7,detail)
  |13 when within 3 detail->Some(7,detail+3)
  |14 when within 3 detail->Some(8,detail)
  |_->None

let seal_evidence state substrate runexe_args runetc_args =
  try
    let write_runexe_now ()=runexe_args write_runexe state substrate in
    let write_runetc_now ()=runetc_args write_runetc substrate in
    write_runexe_now();write_runetc_now();
    sha_init state;sha_update_bytes state substrate 0 192;sha_finish state;
    let rec equal i=i=32||(Bytes.get state(sha_digest+i)=Bytes.get substrate(192+i)&&equal(i+1))in
    if not(equal 0)then None else Some(Bytes.sub_string substrate 0 224,Bytes.sub_string substrate 224 129)
  with Out_of_memory|Invalid_argument _->None

let seal_internal state substrate runexe_args =
  try
    runexe_args write_runexe state substrate;
    sha_init state;sha_update_bytes state substrate 0 192;sha_finish state;
    let rec equal i=i=32||(Bytes.get state(sha_digest+i)=Bytes.get substrate(192+i)&&equal(i+1))in
    if not(equal 0)then None else Some(Bytes.sub_string substrate 0 224)
  with Out_of_memory|Invalid_argument _->None

let phase_of_refusal ordinal = match ordinal with
  |6->1|9->2|10->3|11->4|14->6|_->0

let complete_object_identity object_bytes ordinal =
  if ordinal=1 then zero32 else
  try
    let length=String.length object_bytes in
    if length<264||not(has_string object_bytes 0 "RUNETX02")||u16 object_bytes 8<>2
       ||int32 object_bytes 10<>length then zero32 else
    let cursor=ref 222 and c=int32 object_bytes 186 in
    if c<0||c>33025||not(checked_range object_bytes !cursor c)then zero32 else begin
      cursor:=!cursor+c;
      let rows cap width =
        if not(checked_range object_bytes !cursor 2)then raise Exit;
        let n=u16 object_bytes !cursor in if n<1||n>cap then raise Exit;
        cursor:=!cursor+2;if not(checked_range object_bytes !cursor(width*n))then raise Exit;
        cursor:=!cursor+(width*n)
      in
      rows 50 72;rows 48 56;rows 4 48;rows 64 32;rows 32 48;
      if !cursor+32<>length then zero32 else
      let observed=digest(String.sub object_bytes 0 !cursor)in
      if same_slice observed 0 object_bytes !cursor 32 then digest object_bytes else zero32
    end
  with Exit|Invalid_argument _|Failure _->zero32

type authorized_success={image:string;runexe:string;runetc:string;
  admission_work:int64;execution_work:int64;semantic_memory:int64}
type authorized_outcome=
  |Authorized_success of authorized_success
  |Authorized_refusal of {refusal:refusal;runexe:string option;runetc:string option}

let execute_authorized ~plan ~program_capability ~input =
  let constructor_receipt =
    Program_resource_constructor.Internal.constructor_receipt program_capability in
  let object_bytes =
    Program_resource_constructor.Internal.object_bytes program_capability in
  let storage=try Some(Bytes.make 512 '\000',Bytes.make state_size '\000')with Out_of_memory->None in
  match storage with
  |None->
    Authorized_refusal{refusal={ordinal=14;detail=1;row=0xffff;expected=512L;actual=0L};
      runexe=None;runetc=None}
  |Some(substrate,state)->
  let line_ref=ref None and view_ref=ref None and admit=ref 0L in
  try
    let line=validate_lineage state admit ~plan ~receipt:constructor_receipt ~object_bytes ~input in
    line_ref:=Some line;
    Bytes.fill state 0 state_size '\000';
    admit:=Int64.add !admit(Int64.of_int(String.length object_bytes));
    let view=decode_with_state state object_bytes in view_ref:=Some view;
    let l=get32 state total_length_slot and c=get32 state constants_length_slot in
    admit:=Int64.add !admit(Int64.of_int((l-32)+c));
    admit:=Int64.add !admit 160L;validate_lineage_object line view;
    let ns=get16 state scalar_count_slot and np=get16 state span_count_slot
    and nh=get16 state hash_count_slot and nw=get16 state write_count_slot
    and nv=get16 state verify_count_slot in
    admit:=Int64.add !admit(Int64.of_int
      (72*ns+56*np+48*nh+32*nw));
    validate_total_admission view;
    admit:=Int64.add !admit(Int64.of_int(20+7*ns+10*np+9*nh+10*nw+6*nv));
    validate_family_certificates view;
    admit:=Int64.add !admit(Int64.of_int(10+10*nw+4*nw+(nw*(nw-1)/2)));
    validate_coverage_certificate view;
    admit:=Int64.add !admit 364L;validate_final_identity view;
    if Int64.compare !admit 148061L>0 then refuse ~expected:148061L ~actual:!admit 7 1;
    let image=execute_view view input in
    let execution_work=Int64.of_int(98657+line.input_length)in
    let memory=Int64.of_int(33025+line.input_length+4096)in
    let runexe_args f state substrate=f state substrate ~outcome:0 ~ordinal:0 ~detail:0 ~phase:5
      ~object_sha:(digest object_bytes)~input_sha:line.input_sha ~input_length:line.input_length
      ~output_length:33025 ~row:0xffff ~work:(Int64.add !admit execution_work)
      ~memory ~expected:0L ~actual:0L ~status:0 in
    let runetc_args f substrate=f substrate line ~image_sha:(digest image)~result:0
      ~ordinal:0 ~detail:0 ~status:0 ~work:execution_work ~memory in
    (match seal_evidence state substrate runexe_args runetc_args with
    |Some(runexe,runetc)->
      Authorized_success{image;runexe;runetc;admission_work= !admit;execution_work;semantic_memory=memory}
    |None->Authorized_refusal{refusal={ordinal=14;detail=2;row=0xffff;expected=353L;actual=0L};
      runexe=None;runetc=None})
  with Refuse r ->
    let object_sha=complete_object_identity object_bytes r.ordinal in
    let input_sha=match !line_ref with Some line when r.ordinal>=6&&r.ordinal<=11->line.input_sha|_->zero32 in
    let input_length=String.length input in
    let execution_work,memory=match !view_ref with
      |None->(0L,0L)
      |Some view->
        let st=view.state in
        let w=Int64.add(get64 st(cursor_base+48))
          (Int64.add(get64 st(cursor_base+32))
            (Int64.add(get64 st(cursor_base+40))(Int64.of_int(get32 st(barrier_base+4)))))in
        let m=if bget st barrier_base=0 then 4096L
          else Int64.of_int(33025+String.length input+4096)in(w,m)in
    let work=Int64.add !admit execution_work in
    let runexe_args f state substrate=f state substrate ~outcome:1 ~ordinal:r.ordinal
      ~detail:r.detail ~phase:(phase_of_refusal r.ordinal) ~object_sha ~input_sha
      ~input_length ~output_length:0 ~row:r.row ~work ~memory
      ~expected:r.expected ~actual:r.actual ~status:2 in
    let runetc=match !line_ref,public_refusal r.ordinal r.detail with
      |Some line,Some(po,pd)->Some(fun f substrate->f substrate line ~image_sha:zero32
        ~result:1 ~ordinal:po ~detail:pd ~status:2 ~work:execution_work ~memory)|_->None in
    (match runetc with
    |Some public->(match seal_evidence state substrate runexe_args public with
      |Some(runexe,runetc)->Authorized_refusal{refusal=r;runexe=Some runexe;runetc=Some runetc}
      |None->Authorized_refusal{refusal={ordinal=14;detail=2;row=0xffff;expected=353L;actual=0L};
        runexe=None;runetc=None})
    |None->(match seal_internal state substrate runexe_args with
      |Some runexe->Authorized_refusal{refusal=r;runexe=Some runexe;runetc=None}
      |None->Authorized_refusal{refusal={ordinal=14;detail=2;row=0xffff;expected=224L;actual=0L};
        runexe=None;runetc=None}))
