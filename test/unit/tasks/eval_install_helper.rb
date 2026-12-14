# frozen_string_literal: true

require 'rake'
require 'fileutils'

# The tasks of lib/tasks/eval_install.rake, loaded once into a Rake application of their own, so a
# test runs them the way an app's `rake` does.
module EvalInstallTasks
  APPLICATION = Rake.with_application do
    load File.expand_path('../../../lib/tasks/eval_install.rake', __dir__)
  end

  # An evals/config.yml that pins a dev model and a judge, as an app that set both would have. Every
  # key is optional; tests that need less write their own.
  CONFIG = <<~YAML
    dev:
      provider: openai
      model: gpt-6.1-terra
    judge:
      provider: anthropic
      model: claude-sonnet-5-5
  YAML

  module_function

  # rake "active_genie:eval:<name>[args]". Rake runs a task once per application, so re-enable it.
  def invoke(name, *)
    APPLICATION["active_genie:eval:#{name}"].tap(&:reenable).invoke(*)
  end

  def config!(text = CONFIG)
    FileUtils.mkdir_p(ActiveGenie::Eval.root)
    File.write(ActiveGenie::Eval.path('config.yml'), text)
  end
end
