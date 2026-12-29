# frozen_string_literal: true

require 'spec_helper'
require 'active_support'
require 'active_support/encrypted_file'
require 'fileutils'
require 'pathname'
require 'tmpdir'
require 'yaml'
require 'open3'

# bin/secret NAME: what .kamal/secrets reads, from the env: section of the
# encrypted config/credentials.yml.enc.
RSpec.describe 'bin/secret' do
  let(:root) { Pathname.new(Dir.mktmpdir) }

  before do
    %w[bin config].each { |dir| root.join(dir).mkpath }
    FileUtils.cp File.expand_path('../../bin/secret', __dir__), root.join('bin/secret')
    root.join('config/master.key').write(ActiveSupport::EncryptedFile.generate_key)
    write_credentials('env' => { 'A' => 'cred-a', 'DOLLAR' => 'p$word$1' })
  end

  after { FileUtils.remove_entry(root) }

  def write_credentials(content)
    ActiveSupport::EncryptedFile.new(
      content_path: root.join('config/credentials.yml.enc'), key_path: root.join('config/master.key'),
      env_key: 'UNUSED_KEY', raise_if_missing_key: true
    ).write(content.to_yaml)
  end

  def run_secret(name)
    Open3.capture3({ 'RAILS_MASTER_KEY' => nil }, root.join('bin/secret').to_s, name)
  end

  it 'reads from credentials, ignoring website.env' do
    root.join('website.env').write('A=from-the-file')

    expect(run_secret('A').first).to eq("cred-a\n")
  end

  it 'escapes dollar signs so that Kamal does not expand them' do
    expect(run_secret('DOLLAR').first).to eq("p\\$word\\$1\n")
  end

  it 'answers a missing name blank, without an error' do
    out, err, status = run_secret('OTHER')

    expect([out, err, status.success?]).to eq(["\n", '', true])
  end

  it 'answers blank when the credentials have no env section' do
    write_credentials('secret_key_base' => 'x')

    expect(run_secret('A').first).to eq("\n")
  end

  it 'edits the credentials with --edit, in EDITOR, re-encrypting them' do
    editor = root.join('editor')
    editor.write("#!/bin/sh\nsed -i \"s/cred-a/$1/\" \"$2\"\n")
    editor.chmod(0o755)

    _, err, status = Open3.capture3({ 'EDITOR' => "#{editor} changed" }, root.join('bin/secret').to_s, '--edit')

    expect([err, status.success?]).to eq(['', true])
    expect(run_secret('A').first).to eq("changed\n")
    expect(root.join('config/credentials.yml.enc').read).not_to include 'changed'
  end
end
