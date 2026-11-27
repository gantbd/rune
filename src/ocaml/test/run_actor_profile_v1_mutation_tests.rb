#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "open3"
require "tmpdir"

ROOT = File.expand_path("../../..", __dir__)
SHARED = "src/rust/shared/src/actor_profile.rs"
CODEGEN = "src/rust/smith/src/codegen_rust.rs"
SMITH_MAIN = "src/rust/smith/src/main.rs"
CLASSIFIER = "profile/actor-execution-profile-v1.classifier"

IDENTITY_PATHS = [
  "Makefile",
  "fsm/actor-execution-profile-v1.machine.rune",
  "fsm/actor-execution-profile-v1-tests.machine.rune",
  "req/actor-execution-profile-v1.md",
  "req/actor-execution-profile-v1-test-evidence.md",
  CLASSIFIER,
  SHARED,
  CODEGEN,
  SMITH_MAIN,
  "src/ocaml/actor/actor_profile.ml",
  "src/ocaml/actor/actor_invoke.ml",
  "src/ocaml/actor/actor_profile_test.ml",
  "src/ocaml/test/run_actor_profile_v1_invoke_tests.sh",
  "src/ocaml/test/run_actor_profile_v1_mutation_tests.rb",
  "src/ocaml/test/fixtures/actor-profile-v1/resume.machine.rune",
  "src/ocaml/test/fixtures/actor-profile-v1/make_resume_transcript.rb",
  "src/ocaml/test/fixtures/actor-profile-v1/make_transcript.rb",
  "src/ocaml/test/fixtures/actor-profile-v1/make_hostile_transcripts.rb",
  "src/rust/smith/test/actor_profile_v1_runner/src/main.rs"
].freeze

SHARED_TEST = [
  "cargo", "test", "--offline", "--manifest-path", "src/rust/Cargo.toml",
  "-p", "shared", "--lib"
].freeze
SMITH_TEST = [
  "cargo", "test", "--offline", "--manifest-path", "src/rust/Cargo.toml",
  "-p", "smith"
].freeze
SMITH_COMPELLED_TEST = [
  "cargo", "test", "--offline", "--manifest-path", "src/rust/Cargo.toml",
  "-p", "smith", "codegen_rust::tests::qualified_transcript_adapter_preserves_raw_ports_and_sticky_faults"
].freeze
PROFILE_TEST = ["make", "test-actor-profile-v1"].freeze

Mutant = Struct.new(:name, :path, :before, :after, :command, :all, keyword_init: true)

MUTANTS = [
  Mutant.new(
    name: "fork-classifier", path: CLASSIFIER,
    before: "actor-execution-profile-classifier-v1\n",
    after: "actor-execution-profile-classifier-v1-fork\n", command: SHARED_TEST
  ),
  Mutant.new(
    name: "default-missing-rung", path: SHARED,
    before: "if (outgoing && count != 1) || (!outgoing && count != 0) {",
    after: "if (outgoing && count > 1) || (!outgoing && count != 0) {", command: SHARED_TEST
  ),
  Mutant.new(
    name: "clear-sticky-sentinel", path: SHARED,
    before: "if self.fault.is_some() {\n            return false;\n        }",
    after: "if self.fault.take().is_some() {\n            // mutant clears the sticky sentinel\n            return false;\n        }",
    command: SHARED_TEST
  ),
  Mutant.new(
    name: "publish-provisional-result", path: CODEGEN,
    before: "Err(fault) => profile::SemanticOutcome::TranscriptRefused(fault),",
    after: "Err(_fault) => semantic_outcome(provisional)?,", command: PROFILE_TEST
  ),
  Mutant.new(
    name: "choose-later-refusal", path: CODEGEN,
    before: "if first_refusal.is_none() {",
    after: "if true {", command: PROFILE_TEST, all: true
  ),
  Mutant.new(
    name: "default-first-edge", path: CODEGEN,
    before: "let selected = if eligible.len() == 1 {",
    after: "let selected = if !eligible.is_empty() {", command: PROFILE_TEST
  ),
  Mutant.new(
    name: "consult-chooser-at-compelled-rung", path: CODEGEN,
    before: "                            #rung_ty::Compelled => {\n                                return Err(#refusal_ty::CompelledCardinality {\n                                    eligible: eligible.len(),\n                                });\n                            }",
    after: "                            #rung_ty::Compelled => {\n                                *chooser_calls = chooser_calls.saturating_add(1);\n                                match chooser.choose(self, &eligible) {\n                                    Some(index) if index < eligible.len() => index,\n                                    Some(index) => {\n                                        return Err(#refusal_ty::ChoiceOutOfRange {\n                                            selected: index,\n                                            eligible: eligible.len(),\n                                        });\n                                    }\n                                    None => return Err(#refusal_ty::ChoiceDeclined),\n                                }\n                            }",
    command: SMITH_COMPELLED_TEST
  ),
  Mutant.new(
    name: "accept-out-of-range-choice", path: CODEGEN,
    before: "Some(index) if index < eligible.len() => index,",
    after: "Some(index) => index % eligible.len(),", command: PROFILE_TEST
  ),
  Mutant.new(
    name: "treat-unknown-as-succeeded", path: CODEGEN,
    before: "#invocation_verdict_ty::Unknown => {\n                                        eligible_transition = false;",
    after: "#invocation_verdict_ty::Unknown => {\n                                        eligible_transition = true;",
    command: SMITH_TEST
  ),
  Mutant.new(
    name: "omit-precondition-obligation", path: CODEGEN,
    before: "                            #precondition_check\n                            #invocation_check",
    after: "                            #invocation_check", command: PROFILE_TEST
  ),
  Mutant.new(
    name: "postcondition-after-advancement", path: CODEGEN,
    before: "                        #index => {\n                            #(#postcondition_checks)*\n                            Ok(#advanced_ty {",
    after: "                        #index => {\n                            if false { #(#postcondition_checks)* }\n                            Ok(#advanced_ty {",
    command: PROFILE_TEST
  ),
  Mutant.new(
    name: "accept-emitted-signal-input", path: CODEGEN,
    before: "            pub fn advance<E, C, O>(\n                self,\n                evaluator: &mut E,\n                chooser: &mut C,",
    after: "            pub fn advance<E, C, O>(\n                self,\n                _signal: #signal_ty,\n                evaluator: &mut E,\n                chooser: &mut C,",
    command: SMITH_TEST
  ),
  Mutant.new(
    name: "accept-transcript-surplus", path: SHARED,
    before: "if self.cursor != self.transcript.exchanges.len() {",
    after: "if false {", command: SHARED_TEST
  ),
  Mutant.new(
    name: "ignore-unsupported-field", path: SMITH_MAIN,
    before: "if let Err(error) = admit_actor_profile_raw_ir(&value) {",
    after: "if let Err(error) = Ok::<(), String>(()) {", command: PROFILE_TEST
  ),
  Mutant.new(
    name: "change-authored-order", path: CODEGEN,
    before: "            let eligibility: Vec<TokenStream> = outgoing\n                .iter()\n                .map(|(index, transition)| {",
    after: "            let eligibility: Vec<TokenStream> = outgoing\n                .iter()\n                .rev()\n                .map(|(index, transition)| {",
    command: PROFILE_TEST
  ),
  Mutant.new(
    name: "use-host-endianness", path: SHARED,
    before: "u32::from_be_bytes(\n            self.take(4)?.try_into().expect(\"exact four-byte slice\"),\n        )",
    after: "u32::from_ne_bytes(\n            self.take(4)?.try_into().expect(\"exact four-byte slice\"),\n        )",
    command: SHARED_TEST
  ),
  Mutant.new(
    name: "accept-trailing-input", path: SHARED,
    before: "if decoder.remaining() != 0 {",
    after: "if false {", command: SHARED_TEST
  ),
  Mutant.new(
    name: "observation-controls-result", path: CODEGEN,
    before: "                let _ = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {\n                    observer.observe(&observation);\n                }));",
    after: "                observer.observe(&observation);",
    command: SMITH_TEST
  )
].freeze

def sha(path)
  Digest::SHA256.file(path).hexdigest
end

def manifest(root)
  IDENTITY_PATHS.to_h { |relative| [relative, sha(File.join(root, relative))] }
end

def run(command, root, target)
  env = { "CARGO_TARGET_DIR" => target }
  Open3.capture3(env, *command, chdir: root)
end

def mutate!(root, mutant)
  path = File.join(root, mutant.path)
  source = File.binread(path)
  count = source.scan(Regexp.new(Regexp.escape(mutant.before))).length
  expected = mutant.all ? 3 : 1
  unless count == expected
    abort "MUTATION_HARNESS_ERROR #{mutant.name}: expected #{expected} anchors, found #{count}"
  end
  changed = mutant.all ? source.gsub(mutant.before, mutant.after) : source.sub(mutant.before, mutant.after)
  File.binwrite(path, changed)
end

selected = if ARGV.empty?
             MUTANTS
           else
             requested = ARGV.to_h { |name| [name, true] }
             unknown = requested.keys - MUTANTS.map(&:name)
             abort "unknown mutant(s): #{unknown.join(', ')}" unless unknown.empty?
             MUTANTS.select { |mutant| requested[mutant.name] }
           end

Dir.mktmpdir("actor-profile-v1-mutants-") do |directory|
  workspace = File.join(directory, "workspace")
  FileUtils.mkdir_p(workspace)
  archive_path = ENV["ACTOR_PROFILE_CANDIDATE_ARCHIVE"]
  archive = if archive_path && !archive_path.empty?
              File.open(archive_path, "rb")
            else
              IO.popen(["git", "-C", ROOT, "archive", "HEAD"], "rb")
            end
  Open3.popen3("tar", "-x", "-C", workspace) do |stdin, _stdout, stderr, wait|
    IO.copy_stream(archive, stdin)
    stdin.close
    error = stderr.read
    abort "cannot extract candidate: #{error}" unless wait.value.success?
  end
  if archive_path && !archive_path.empty?
    archive.close
  else
    Process.wait(archive.pid)
    abort "cannot archive candidate" unless $?.success?
  end

  original = manifest(workspace)
  pristine = IDENTITY_PATHS.to_h do |relative|
    [relative, File.binread(File.join(workspace, relative))]
  end
  target = File.join(workspace, "src/rust/target")

  selected.each_with_index do |mutant, index|
    IDENTITY_PATHS.each do |relative|
      File.binwrite(File.join(workspace, relative), pristine.fetch(relative))
    end
    mutate!(workspace, mutant)
    stdout, stderr, status = run(mutant.command, workspace, target)
    if status.success?
      abort "MUTANT_SURVIVED #{mutant.name}: #{mutant.command.join(' ')}"
    end
    puts "MUTANT_KILLED #{index + 1}/#{selected.length} #{mutant.name}"
    if ENV["ACTOR_MUTATION_VERBOSE"] == "1"
      warn((stdout + stderr).lines.last(12).join)
    end
    File.binwrite(File.join(workspace, mutant.path), pristine.fetch(mutant.path))
    restored = manifest(workspace)
    abort "RESTORATION_FAILED #{mutant.name}" unless restored == original
  end

  stdout, stderr, status = run(PROFILE_TEST, workspace, target)
  unless status.success?
    warn((stdout + stderr).lines.last(40).join)
    abort "RESTORED_BASELINE_FAILED"
  end
  abort "FINAL_IDENTITY_MISMATCH" unless manifest(workspace) == original
  puts "MUTATION_CAMPAIGN_PASS killed=#{selected.length} restoration=exact baseline=pass"
end
