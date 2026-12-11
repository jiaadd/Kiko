#!/usr/bin/env ruby
# Deterministic project regeneration. Does not build or run the application.
require 'xcodeproj'
require 'fileutils'

root = File.expand_path('..', __dir__)
project_path = File.join(root, 'Kiko.xcodeproj')
# Signing is user configuration. Capture it before rebuilding project metadata.
# Include SDK-qualified variants; entitlements remain the explicit app contract below.
signing_key = /\A(?:CODE_SIGN_STYLE|DEVELOPMENT_TEAM|CODE_SIGN_IDENTITY|PROVISIONING_PROFILE|PROVISIONING_PROFILE_SPECIFIER)(?:\[.+\])?\z/
existing_signing = {}
existing_signing_attributes = {}
if File.exist?(File.join(project_path, 'project.pbxproj'))
  existing = Xcodeproj::Project.open(project_path)
  existing.targets.each do |target|
    target.build_configurations.each do |config|
      existing_signing[[target.name, config.name]] = config.build_settings.select { |key, _| signing_key.match?(key) }
    end
    attributes = existing.root_object.attributes.fetch('TargetAttributes', {}).fetch(target.uuid, {})
    existing_signing_attributes[target.name] = attributes.select { |key, _| ['DevelopmentTeam', 'ProvisioningStyle'].include?(key) }
  end
end
project = Xcodeproj::Project.new(project_path)
project.root_object.attributes['LastUpgradeCheck'] = '2600'
project.root_object.development_region = 'en'
project.root_object.known_regions = ['en', 'Base']
app = project.new_target(:application, 'Kiko', :ios, '16.0')
tests = project.new_target(:unit_test_bundle, 'KikoTests', :ios, '16.0')
tests.add_dependency(app)
# xcodeproj's bundled SDK version can lag Xcode. Resolve system frameworks using SDKROOT.
project.files.select { |ref| ref.path.end_with?('.framework') }.each do |ref|
  ref.path = 'System/Library/Frameworks/' + File.basename(ref.path)
  ref.source_tree = 'SDKROOT'
end

app_group = project.main_group.new_group('Kiko', 'Kiko')
groups = { 'Kiko' => app_group }
Dir.glob(File.join(root, 'Kiko', '**', '*.swift')).sort.each do |path|
  relative = path.delete_prefix(root + '/')
  parent = File.dirname(relative)
  parts = parent.split('/').drop(1)
  current = 'Kiko'
  group = app_group
  parts.each do |part|
    key = current + '/' + part
    groups[key] ||= group.new_group(part, part)
    group = groups[key]
    current = key
  end
  app.source_build_phase.add_file_reference(group.new_file(File.basename(relative)))
end
resources = groups['Kiko/Resources'] ||= app_group.new_group('Resources', 'Resources')
resources.new_file('Info.plist')
resources.new_file('Kiko.entitlements')
project.root_object.attributes['TargetAttributes'] = [app, tests].to_h do |target|
  attributes = (existing_signing_attributes[target.name] || {}).dup
  [target.uuid, attributes]
end
app.resources_build_phase.add_file_reference(resources.new_file('PrivacyInfo.xcprivacy'))
app.resources_build_phase.add_file_reference(resources.new_file('AppConfiguration.plist'))
app.resources_build_phase.add_file_reference(resources.new_file('LaunchScreen.storyboard'))
%w[EntrySupport.zip EntrySupportManifest.json].each do |name|
  app.resources_build_phase.add_file_reference(resources.new_file(name))
end
legal = resources.new_group('Legal', 'Legal')
Dir.glob(File.join(root, 'Kiko', 'Resources', 'Legal', '*.html')).sort.each do |path|
  app.resources_build_phase.add_file_reference(legal.new_file(File.basename(path)))
end
Dir.glob(File.join(root, 'Kiko', 'Resources', '*.xcassets')).sort.each do |path|
  app.resources_build_phase.add_file_reference(resources.new_file(File.basename(path)))
end
test_group = project.main_group.new_group('KikoTests', 'KikoTests')
Dir.glob(File.join(root, 'KikoTests', '*.swift')).sort.each do |path|
  tests.source_build_phase.add_file_reference(test_group.new_file(File.basename(path)))
end

[app, tests].each do |target|
  target.build_configurations.each do |config|
    config.build_settings.merge!({
      'SWIFT_VERSION' => '5.0', 'IPHONEOS_DEPLOYMENT_TARGET' => '16.0',
      'SWIFT_STRICT_CONCURRENCY' => 'targeted', 'SWIFT_DEFAULT_ACTOR_ISOLATION' => 'nonisolated',
      'SWIFT_APPROACHABLE_CONCURRENCY' => 'NO', 'TARGETED_DEVICE_FAMILY' => '1',
      'CODE_SIGN_STYLE' => 'Automatic', 'MARKETING_VERSION' => '1.0.0',
      'CURRENT_PROJECT_VERSION' => '1', 'ENABLE_USER_SCRIPT_SANDBOXING' => 'YES',
      'SUPPORTED_PLATFORMS' => 'iphoneos iphonesimulator'
    })
    config.build_settings.merge!(existing_signing.fetch([target.name, config.name], {}))
  end
end
app.build_configurations.each do |config|
  config.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Kiko/Resources/Kiko.entitlements'
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = config.name == 'Debug' ? 'im.seex.sao2' : 'com.kiko.travelcommunity'
  config.build_settings['INFOPLIST_FILE'] = 'Kiko/Resources/Info.plist'
  config.build_settings['GENERATE_INFOPLIST_FILE'] = 'NO'
end
tests.build_configurations.each do |config|
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = config.name == 'Debug' ? 'im.seex.sao2.tests' : 'com.kiko.travelcommunity.tests'
  config.build_settings['GENERATE_INFOPLIST_FILE'] = 'YES'
  config.build_settings['TEST_HOST'] = '$(BUILT_PRODUCTS_DIR)/Kiko.app/Kiko'
  config.build_settings['BUNDLE_LOADER'] = '$(TEST_HOST)'
end
project.predictabilize_uuids
# A second pass stabilizes dependency proxies after their remote target IDs are mapped.
project.predictabilize_uuids
project.save
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(app)
scheme.add_test_target(tests)
scheme.set_launch_target(app)
scheme.archive_action.build_configuration = 'Debug'
scheme.profile_action.build_configuration = 'Debug'
scheme.save_as(project_path, 'Kiko', true)
app_store_scheme = Xcodeproj::XCScheme.new
app_store_scheme.add_build_target(app)
app_store_scheme.add_test_target(tests)
app_store_scheme.set_launch_target(app)
app_store_scheme.save_as(project_path, 'Kiko App Store', true)
FileUtils.rm_f(File.join(project_path, 'xcshareddata/xcschemes/Kiko Local.xcscheme'))
puts 'Generated Kiko.xcodeproj (no build performed).'
