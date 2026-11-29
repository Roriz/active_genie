# frozen_string_literal: true

require 'rake'

# The tasks of lib/tasks/eval.rake, loaded once into a Rake application of their own, so a test runs
# them the way an app's `rake` does. Only the free ones are ever invoked from a test.
module EvalTasks
  APPLICATION = Rake.with_application do
    load File.expand_path('../../../lib/tasks/eval.rake', __dir__)
  end

  module_function

  # rake "active_genie:eval:<name>[args]". Rake runs a task once per application, so re-enable it, and
  # its :environment prerequisite with it.
  def invoke(name, *)
    APPLICATION['environment'].reenable
    APPLICATION["active_genie:eval:#{name}"].tap(&:reenable).invoke(*)
  end
end
