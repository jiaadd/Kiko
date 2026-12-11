#!/usr/bin/env ruby
# Structural inspection only. No compiler, tests, simulator, or application launch.
require 'xcodeproj'
root = File.expand_path('..', __dir__)
project = Xcodeproj::Project.open(File.join(root, 'Kiko.xcodeproj'))
missing = project.files.reject { |ref| ref.source_tree == 'BUILT_PRODUCTS_DIR' || ref.source_tree == 'SDKROOT' }
                 .reject { |ref| File.exist?(ref.real_path) }
abort "Missing file references: #{missing.map(&:path).join(', ')}" unless missing.empty?

app = project.targets.find { |t| t.name == 'Kiko' }
tests = project.targets.find { |t| t.name == 'KikoTests' }
abort 'Expected app and test targets' unless app && tests
source_paths = app.source_build_phase.files_references.map { |f| File.expand_path(f.real_path) }.sort
expected = Dir.glob(File.join(root, 'Kiko', '**', '*.swift')).sort
abort 'App source membership mismatch' unless source_paths == expected
test_paths = tests.source_build_phase.files_references.map { |f| File.expand_path(f.real_path) }.sort
abort 'Test source membership mismatch' unless test_paths == Dir.glob(File.join(root, 'KikoTests', '*.swift')).sort
resources = app.resources_build_phase.files_references.map(&:path)
abort 'Missing privacy manifest resource' unless resources.count('PrivacyInfo.xcprivacy') == 1
privacy = Xcodeproj::Plist.read_from_path(File.join(root, 'Kiko/Resources/PrivacyInfo.xcprivacy'))
abort 'Unexpected privacy tracking declaration' unless privacy['NSPrivacyTracking'] == false
required_api = privacy.fetch('NSPrivacyAccessedAPITypes')
abort 'Missing local elapsed-time API reason' unless required_api.any? { |entry| entry['NSPrivacyAccessedAPIType'] == 'NSPrivacyAccessedAPICategorySystemBootTime' && entry['NSPrivacyAccessedAPITypeReasons'] == ['35F9.1'] }
abort 'Do not infer an empty data collection declaration' if privacy['NSPrivacyCollectedDataTypes'] == []
abort 'Missing app configuration resource' unless resources.include?('AppConfiguration.plist')
%w[EntrySupport.zip EntrySupportManifest.json].each do |name|
  abort "Missing bundled feedback resource: #{name}" unless resources.count(name) == 1
end
%w[terms.html privacy.html].each do |name|
  abort "Missing legal document resource: #{name}" unless resources.count(name) == 1
end
abort 'Info.plist must not be copied as a resource' if resources.include?('Info.plist')
catalogs = Dir.glob(File.join(root, 'Kiko', 'Resources', '*.xcassets')).map { |path| File.basename(path) }.sort
abort 'Asset catalog resource membership mismatch' unless resources.grep(/\.xcassets$/).sort == catalogs
info = Xcodeproj::Plist.read_from_path(File.join(root, 'Kiko/Resources/Info.plist'))
entitlements = Xcodeproj::Plist.read_from_path(File.join(root, 'Kiko/Resources/Kiko.entitlements'))
abort 'Unexpected push entitlement for push-disabled app' if entitlements.key?('aps-environment')
abort 'Unexpected push environment in Info.plist' if info.key?('KikoPushEnvironment')
abort 'Unexpected background mode' if info.key?('UIBackgroundModes')
capability = project.root_object.attributes.dig('TargetAttributes', app.uuid, 'SystemCapabilities', 'com.apple.Push', 'enabled')
abort 'Unexpected enabled Push capability' if capability.to_s == '1'
abort 'Entitlements must not be copied as a resource' if resources.include?('Kiko.entitlements')
# Team absence or a blank value is unset. Validate existing configuration, never
# require a developer account or overwrite a user's Manual/Automatic choice.
def check_signing_value(key, value)
  case key
  when 'DEVELOPMENT_TEAM', 'DevelopmentTeam'
    abort 'Invalid signing team shape' unless value.is_a?(String) && (value.strip.empty? || /\A[A-Z0-9]{10}\z/.match?(value))
  when 'CODE_SIGN_STYLE', 'ProvisioningStyle'
    abort 'Unknown signing style' unless ['Automatic', 'Manual'].include?(value)
  end
end
[app, tests].each do |target|
  target.build_configurations.each do |config|
    config.build_settings.each do |key, value|
      check_signing_value(key.split('[', 2).first, value)
    end
  end
  attributes = project.root_object.attributes.fetch('TargetAttributes', {}).fetch(target.uuid, {})
  attributes.each { |key, value| check_signing_value(key, value) }
end
app.build_configurations.each do |config|
  abort 'Unexpected push build environment' if config.build_settings.key?('KIKO_PUSH_ENVIRONMENT')
  abort 'App signing path mismatch' unless config.build_settings['CODE_SIGN_ENTITLEMENTS'] == 'Kiko/Resources/Kiko.entitlements'
  expected_bundle = config.name == 'Debug' ? 'im.seex.sao2' : 'com.kiko.travelcommunity'
  abort 'Unexpected bundle identifier' unless config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] == expected_bundle
  abort 'Unexpected Swift mode' unless config.build_settings['SWIFT_VERSION'] == '5.0'
  abort 'Unexpected deployment target' unless config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] == '16.0'
end
tests.build_configurations.each do |config|
  expected_bundle = config.name == 'Debug' ? 'im.seex.sao2.tests' : 'com.kiko.travelcommunity.tests'
  abort 'Unexpected test bundle identifier' unless config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] == expected_bundle
end
abort 'URL name must use the active bundle' unless info.fetch('CFBundleURLTypes').any? { |type| type['CFBundleURLName'] == '$(PRODUCT_BUNDLE_IDENTIFIER).auth' && type.fetch('CFBundleURLSchemes', []).include?('kiko') }
abort 'Missing bundle-matching URL scheme' unless info.fetch('CFBundleURLTypes').flat_map { |type| type.fetch('CFBundleURLSchemes', []) }.count('$(PRODUCT_BUNDLE_IDENTIFIER)') == 1
scheme = Xcodeproj::XCScheme.new(File.join(root, 'Kiko.xcodeproj/xcshareddata/xcschemes/Kiko.xcscheme'))
abort 'Kiko archive configuration mismatch' unless scheme.archive_action.build_configuration == 'Debug'
app_store_scheme = Xcodeproj::XCScheme.new(File.join(root, 'Kiko.xcodeproj/xcshareddata/xcschemes/Kiko App Store.xcscheme'))
abort 'App Store archive configuration mismatch' unless app_store_scheme.archive_action.build_configuration == 'Release'
puts "Project structure OK: #{source_paths.length} app sources, #{test_paths.length} test sources; no build performed."
