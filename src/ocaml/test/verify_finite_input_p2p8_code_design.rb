#!/usr/bin/env ruby
require "digest"
require "open3"

root = ARGV.fetch(0)
scry = ARGV.fetch(1)
source_path = File.join(root, "fsm/smith-finite-input-table.machine.rune")
source = File.binread(source_path)
def assert(label, condition); abort "FAIL #{label}" unless condition; end
assert("CODE source digest", Digest::SHA256.hexdigest(source) == "049c987d22272271c7f149257a41a75cc007a82cdd71ef78e78a51d9583ecd27")
ir, error, status = Open3.capture3(scry, source_path)
abort "FAIL CODE Scry: #{error}" unless status.success?
assert("CODE IR digest", Digest::SHA256.hexdigest(ir) == "346865ed3e17fe5211c2118f42739d3ee58c7fc5fd3786bcc3ec00e4a3cea9fe")
assert("initial fact", ir.include?("(initial validated-finite-input)"))
assert("two transitions", ir.scan(/\(transition \(from /).length == 2)
assert("projection edge", ir.scan(/\(transition \(from validated-finite-input\) \(to projected-rftb-v1\)\s+\(on project-rftb-v1\)/).length == 1)
assert("verification edge", ir.scan(/\(transition \(from projected-rftb-v1\) \(to verified-rftb-v1\)\s+\(on verify-rftb-v1\)/).length == 1)
assert("no alternate validated edge", ir.scan(/\(transition \(from validated-finite-input\)/).length == 1)
assert("no alternate projected edge", ir.scan(/\(transition \(from projected-rftb-v1\)/).length == 1)
assert("terminal verified", ir.scan(/\(transition \(from verified-rftb-v1\)/).empty?)
forbidden = %w[codegen native interpreter effect child consumer target-selector evidence-sealed receipt workspace observer]
forbidden.each { |word| assert("excluded #{word}", !source.downcase.include?(word)) }
assert("candidate absent", !File.exist?(File.join(root, "src/ocaml/p2/smith_finite_input_table.ml")))
system("shasum", "-a", "256", "-c", "P2P8-TEST-DESIGN-MANIFEST.sha256", chdir: root, exception: true)
system("shasum", "-a", "256", "-c", "P1-CANDIDATE-MANIFEST.sha256", chdir: root, exception: true)
system("shasum", "-a", "256", "-c", "P1-P2P8-ORACLE-MANIFEST.sha256", chdir: root, exception: true)
system("sh", File.join(root, "src/ocaml/test/run_finite_input_p2p8_test_design_tests.sh"), exception: true)
system("shasum", "-a", "256", "-c", "P2P7-CANDIDATE-MANIFEST.sha256", chdir: root, exception: true)
system("sh", File.join(root, "src/ocaml/test/run_finite_input_p2p7_tests.sh"), exception: true)
puts "PASS P2.8 canonical CODE design: exact two-edge projection/verification lifecycle; candidate absent"
