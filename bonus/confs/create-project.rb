user = User.find_by_username!('root')
path = 'root/ael-mouz-iot-config'
project = Project.find_by_full_path(path)
unless project
  result = Projects::CreateService.new(user, {
    name: 'ael-mouz-iot-config', path: 'ael-mouz-iot-config',
    namespace_id: user.namespace.id, visibility_level: 20,
    initialize_with_readme: false
  }).execute
  project = if result.is_a?(Project)
              result
            elsif result.is_a?(Hash)
              result[:project]
            elsif result.respond_to?(:payload)
              result.payload[:project]
            end
end
abort 'Project creation returned no Project' unless project
abort "Project creation failed: #{project.errors.full_messages.join(', ')}" unless project.persisted?
abort 'The lab project must allow anonymous reads' unless project.public?
puts "Local GitLab project ready: #{project.full_path}"
