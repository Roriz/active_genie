# frozen_string_literal: true

require 'fileutils'

namespace :active_genie do
  desc 'Install active_genie configuration file'
  task :install do
    source = File.join(__dir__, 'templates', 'active_genie.rb')
    target = File.join('config', 'initializers', 'active_genie.rb')

    if File.exist?(target)
      puts "#{target} already exists; skipping."
    else
      FileUtils.mkdir_p(File.dirname(target))
      FileUtils.cp(source, target)
      puts 'Successfully installed active_genie!'
    end
  end
end
