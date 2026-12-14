# frozen_string_literal: true

require_relative '../test_helper'
require 'rake'
require 'tmpdir'

class InstallTaskTest < Minitest::Test
  INSTALL_RAKE = File.expand_path('../../../lib/tasks/install.rake', __dir__)

  def setup
    @app = Dir.mktmpdir('ag_install_')
    @previous_app = Rake.application
    Rake.application = Rake::Application.new
    load INSTALL_RAKE
  end

  def teardown
    Rake.application = @previous_app
    FileUtils.rm_rf(@app)
  end

  def test_install_creates_initializer_and_skips_existing_file
    Dir.chdir(@app) do
      out, = capture_io { Rake::Task['active_genie:install'].invoke }
      target = File.join('config', 'initializers', 'active_genie.rb')

      assert_includes out, 'Successfully installed active_genie!'
      assert_path_exists target

      File.write(target, "# custom configuration\n")
      Rake::Task['active_genie:install'].reenable
      second_out, = capture_io { Rake::Task['active_genie:install'].invoke }

      assert_includes second_out, "#{target} already exists; skipping."
      assert_equal "# custom configuration\n", File.read(target)
    end
  end
end
