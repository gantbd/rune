#!/usr/bin/ruby --disable-gems
# frozen_string_literal: true

# Independent comparator for pre-run v2 commit 40b69dff. No TEST input.
module DirectC0Sha256V1
  K = [0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2].freeze
  H = [0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19].freeze
  module_function
  def r(x,n); ((x >> n) | (x << (32-n))) & 0xffff_ffff; end
  def digest(input)
    bytes=input.b.dup; bits=bytes.bytesize*8; bytes << "\x80".b
    bytes << "\x00".b until bytes.bytesize % 64 == 56
    bytes << [bits >> 32,bits & 0xffff_ffff].pack("N2"); h=H.dup
    bytes.bytes.each_slice(64) do |slice|
      w=slice.pack("C*").unpack("N16")+Array.new(48,0)
      16.upto(63){|i| s0=r(w[i-15],7)^r(w[i-15],18)^(w[i-15]>>3); s1=r(w[i-2],17)^r(w[i-2],19)^(w[i-2]>>10); w[i]=(w[i-16]+s0+w[i-7]+s1)&0xffff_ffff}
      a,b,c,d,e,f,g,z=h
      64.times do |i|
        t1=(z+(r(e,6)^r(e,11)^r(e,25))+((e&f)^((~e)&g))+K[i]+w[i])&0xffff_ffff
        t2=((r(a,2)^r(a,13)^r(a,22))+((a&b)^(a&c)^(b&c)))&0xffff_ffff
        z,g,f,e,d,c,b,a=g,f,e,(d+t1)&0xffff_ffff,c,b,a,(t1+t2)&0xffff_ffff
      end
      h=h.zip([a,b,c,d,e,f,g,z]).map{|x,y|(x+y)&0xffff_ffff}
    end
    h.pack("N8")
  end
end

module DirectC0PayloadComparatorV1
  extend self
  SHA=DirectC0Sha256V1
  FILES=["direct-c0-builder-dev-v1.lineage.json","direct-c0-builder-dev-v1.payload.sha256","src/rust/smith/src/builder_projection.rs","src/rust/smith/src/main.rs"].freeze
  DIRS=["src","src/rust","src/rust/smith","src/rust/smith/src"].freeze
  ALL=(FILES+DIRS).sort.freeze
  PAYLOAD=["direct-c0-builder-dev-v1.lineage.json","src/rust/smith/src/builder_projection.rs","src/rust/smith/src/main.rs"].freeze
  REASON={missing:1,extra:2,metadata:3,codec:4,row:5,digest:6,bytes:7,lineage:8}.freeze
  class Mismatch < StandardError
    attr_reader :reason,:step,:path
    def initialize(reason,step,path); @reason,@step,@path=reason,step,path; super(reason.to_s); end
  end
  def refuse(reason,step,path=15); raise Mismatch.new(reason,step,path); end
  def paths(root)
    found=[]; walk=lambda do |rel|
      stat=File.lstat(File.join(root,rel)); found << rel
      Dir.children(File.join(root,rel)).sort.each{|n|walk.call(File.join(rel,n))} if stat.directory?
    end
    Dir.children(root).sort.each{|n|walk.call(n)}; found.sort
  rescue Errno::ENOENT; refuse(:missing,0); end
  def no_xattr(path,ordinal)
    output=IO.popen(["/usr/bin/xattr","-l",path],"rb", &:read); status=$?
    refuse(:metadata,1,ordinal) unless status && status.success? && output.empty?
  end
  def tree(root)
    found=paths(root); missing=ALL-found; extra=found-ALL
    refuse(:missing,0,ALL.index(missing.first)||15) unless missing.empty?
    refuse(:extra,0) unless extra.empty?
    ALL.each_with_index do |rel,i|
      path=File.join(root,rel); stat=File.lstat(path)
      if DIRS.include?(rel)
        refuse(:metadata,1,i) unless stat.directory? && (stat.mode&0o777)==0o700
      else
        refuse(:metadata,1,i) unless stat.file? && (stat.mode&0o177777)==0o100600 && stat.nlink==1
      end
      no_xattr(path,i)
    end
  end
  def manifest(root)
    bytes=File.binread(File.join(root,"direct-c0-builder-dev-v1.payload.sha256"),65_537)
    refuse(:codec,2) if bytes.bytesize>65_536
    lines=bytes.split("\n",-1); refuse(:codec,2) unless lines.shift=="DC0P1" && lines.pop=="" && lines.length==3
    rows=lines.map do |line|
      m=/\A([0-9a-f]{64}) (0|[1-9][0-9]*) 100600 ([!-~]+)\z/.match(line); refuse(:codec,2) unless m
      [m[3],m[2].to_i,[m[1]].pack("H*")]
    end
    refuse(:row,2) unless rows.map(&:first)==PAYLOAD; [bytes,rows]
  end
  def files(root,rows,manifest_bytes)
    total=manifest_bytes.bytesize; out={"direct-c0-builder-dev-v1.payload.sha256"=>manifest_bytes}
    rows.each do |rel,size,want|
      refuse(:digest,3,ALL.index(rel)||15) if size>262_144
      bytes=File.binread(File.join(root,rel),262_145); refuse(:digest,3,ALL.index(rel)||15) if bytes.bytesize!=size || SHA.digest(bytes)!=want
      total+=bytes.bytesize; out[rel]=bytes
    end
    refuse(:digest,3) if total>524_288; out
  end
  def dc0i(bytes)
    lines=bytes.split("\n",-1); raise "DC0I1" unless lines.shift=="DC0I1" && lines.pop=="" && lines.length==8
    lines.each{|x|raise "DC0I1 row" unless /\A[0-9a-f]{64} (0|[1-9][0-9]*) 100400 [!-~]+\z/.match?(x)}; bytes
  end
  def dc0g(bytes)
    raise "DC0G1" unless bytes.bytesize>=49 && bytes.byteslice(0,5)=="DC0G1" && bytes.byteslice(5,2).unpack1("n")==1
    size=bytes.byteslice(7,8).unpack1("Q>"); digest=bytes.byteslice(15,32); n=bytes.byteslice(47,2).unpack1("n")
    raise "DC0G1" unless bytes.bytesize==49+n && bytes.byteslice(49,n)=="DirectC0BuilderDevV1.rb"; [size,digest]
  end
  def lineage(input,identity)
    size,digest=dc0g(identity)
    t='{"format":"DirectC0BuilderDevLineageV1","version":1,"projection_commit":"6844891b11f9ac5a927b4e97a333bf8714600b3a","projection_contract_sha256":"7df97aad923f8408b575d945bbc453535aae47dbd69c4487fd6395023904e7b5","projection_fsm_sha256":"8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8","target_commit":"20f615644034c302566cc584856c405401c5da09","target_contract_sha256":"314af8e9cd8a056ea48fc545d59678551e0edcfe40e428d697a9c4d5adbcdf06","target_fsm_sha256":"2c55ebba629dd60ace6f36491cba74585b8d051f8b6ccaa3d96663857af58275","baseline_commit":"389954d2b61696fbc1551237abe2e8f84f39f3ba","baseline_tree":"10df794113f3a400334e3eca96fa3fc302e5aadf","input_manifest_sha256":"I64","generator_identity_sha256":"GI64","generator_source_size":GSIZE,"generator_source_sha256":"G64","ruby_sha256":"4d57327e7abe67e1c3f84a0869f4239b3324a3d7ea20a70077450e688282fe4f","profile":"DirectC0BuilderDevV1"}'
    t.gsub("I64",SHA.digest(input).unpack1("H*")).gsub("GI64",SHA.digest(identity).unpack1("H*")).gsub("GSIZE",size.to_s).gsub("G64",digest.unpack1("H*"))+"\n"
  end
  def compare(a_root,b_root,input_path,identity_path)
    input=dc0i(File.binread(input_path,524_289)); identity=File.binread(identity_path,262_145); dc0g(identity)
    tree(a_root); tree(b_root); am,ar=manifest(a_root); bm,br=manifest(b_root); a=files(a_root,ar,am); b=files(b_root,br,bm)
    FILES.each{|rel|refuse(:bytes,5,ALL.index(rel)||15) unless a.fetch(rel)==b.fetch(rel)}
    refuse(:lineage,6,ALL.index("direct-c0-builder-dev-v1.lineage.json")) unless a.fetch("direct-c0-builder-dev-v1.lineage.json")==lineage(input,identity)
    [0,0,0xffff_ffff,input,dc0g(identity)[1],am,bm]
  rescue Mismatch=>e
    [1,REASON.fetch(e.reason),e.step*16+e.path,(File.binread(input_path) rescue "".b),(dc0g(File.binread(identity_path))[1] rescue "\x00".b*32),"".b,"".b]
  end
  def receipt(x)
    result,reason,ordinal,input,generator,am,bm=x
    "DC0C1".b+[1].pack("n")+[result,reason].pack("CC")+[ordinal].pack("N")+SHA.digest(input)+generator+(am.empty? ? "\x00".b*32 : SHA.digest(am))+(bm.empty? ? "\x00".b*32 : SHA.digest(bm))
  end
  def run(argv)
    raise "usage" unless argv.length==7 && argv[0]=="--compare" && argv[3]=="--custody"
    output=argv[6]; raise "receipt exists" if File.exist?(output)
    bytes=receipt(compare(argv[1],argv[2],argv[4],argv[5])); File.open(output,File::WRONLY|File::CREAT|File::EXCL,0o600){|f|f.write(bytes)}
  end
end
DirectC0PayloadComparatorV1.run(ARGV) if $PROGRAM_NAME==__FILE__
