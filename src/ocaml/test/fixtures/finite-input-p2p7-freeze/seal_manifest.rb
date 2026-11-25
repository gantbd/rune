#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"

root = File.expand_path(__dir__)
files = Dir.chdir(root) do
  Dir.glob("**/*", File::FNM_DOTMATCH).select { |path| File.file?(path) && path != "MANIFEST.sha256" }.sort
end
manifest = files.map do |path|
  "#{Digest::SHA256.file(File.join(root, path)).hexdigest}  #{path}\n"
end.join
File.binwrite(File.join(root, "MANIFEST.sha256"), manifest)
puts "sealed #{files.length} files"
