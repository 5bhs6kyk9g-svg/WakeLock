# OUT OF DATE: this generator predates the Signature redesign and would drop files.
# Do NOT run it; edit WakeLock.xcodeproj with Xcode or the xcodeproj gem instead.
abort('generate_project.rb is out of date; see the comment at the top') unless ENV['FORCE_STALE_GENERATOR']
#!/usr/bin/env ruby
# Generates WakeLock.xcodeproj (iOS app + WidgetKit extension) with the CocoaPods
# `xcodeproj` gem, so the project can be (re)built without Xcode's GUI.
#   gem install xcodeproj && ruby scripts/generate_project.rb
require 'xcodeproj'
require 'fileutils'

ROOT = File.expand_path('..', __dir__)
PROJECT_PATH = File.join(ROOT, 'WakeLock.xcodeproj')
IOS = '26.1'

FileUtils.rm_rf(PROJECT_PATH)
project = Xcodeproj::Project.new(PROJECT_PATH, false, 60)
project.root_object.compatibility_version = 'Xcode 15.0'
project.root_object.attributes['LastSwiftUpdateCheck'] = '2600'
project.root_object.attributes['LastUpgradeCheck'] = '2600'

# Project-level configs inherit the signing xcconfig.
xcconfig = project.new_file('Config/Signing.xcconfig')
project.build_configurations.each do |c|
  c.base_configuration_reference = xcconfig
  c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = IOS
  c.build_settings['SWIFT_VERSION'] = '5.0'
end

app = project.new_target(:application, 'WakeLock', :ios, IOS)
widget = project.new_target(:app_extension, 'WakeLockWidget', :ios, IOS)
# Drop the gem's hard-coded SDK Foundation.framework links (autolinking handles it).
[app, widget].each { |t| t.frameworks_build_phase.files.dup.each { |f| f.remove_from_project } }
project.frameworks_group.recursive_children.select { |r| r.is_a?(Xcodeproj::Project::Object::PBXFileReference) }.each(&:remove_from_project)

def add_sources(project, target, group_path, files)
  group = project.main_group[group_path] || project.main_group.new_group(group_path, group_path)
  refs = files.map { |f| group.files.find { |r| r.path == f } || group.new_reference(f) }
  target.add_file_references(refs)
  refs
end

shared = %w[WakeMetadata.swift DiagnosticLog.swift StopWakeAlarmIntent.swift OpenWakeLockIntent.swift]
add_sources(project, app, 'WakeLock',
            %w[WakeLockApp.swift ContentView.swift SequenceController.swift SoundOption.swift])
add_sources(project, app, 'Shared', shared)
add_sources(project, widget, 'Shared', shared)
add_sources(project, widget, 'WakeLockWidget', %w[WakeLockWidget.swift])

# Info.plists are referenced (not compiled) so they appear in the navigator.
project.main_group['WakeLock'].new_reference('Info.plist')
project.main_group['WakeLockWidget'].new_reference('Info.plist')

# Sound resources.
sounds = project.main_group['WakeLock'].new_group('Sounds', 'Sounds')
Dir.children(File.join(ROOT, 'WakeLock', 'Sounds')).sort.each do |f|
  app.resources_build_phase.add_file_reference(sounds.new_reference(f))
end

common = {
  'CODE_SIGN_STYLE' => 'Automatic',
  'DEVELOPMENT_TEAM' => '$(DEVELOPMENT_TEAM)',
  'IPHONEOS_DEPLOYMENT_TARGET' => IOS,
  'SWIFT_VERSION' => '5.0',
  'TARGETED_DEVICE_FAMILY' => '1',
  'MARKETING_VERSION' => '0.1',
  'CURRENT_PROJECT_VERSION' => '1',
  'GENERATE_INFOPLIST_FILE' => 'YES',
  'SWIFT_EMIT_LOC_STRINGS' => 'NO',
  'ENABLE_USER_SCRIPT_SANDBOXING' => 'YES',
}

app.build_configurations.each do |c|
  c.build_settings.merge!(common)
  c.build_settings.merge!(
    'PRODUCT_NAME' => '$(TARGET_NAME)',
    'PRODUCT_BUNDLE_IDENTIFIER' => '$(WAKELOCK_BUNDLE_ID)',
    'INFOPLIST_FILE' => 'WakeLock/Info.plist',
    'INFOPLIST_KEY_CFBundleDisplayName' => 'WakeLock',
    'INFOPLIST_KEY_UILaunchScreen_Generation' => 'YES',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations' => 'UIInterfaceOrientationPortrait',
    'INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents' => 'YES',
    'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @executable_path/Frameworks',
    'ASSETCATALOG_COMPILER_APPICON_NAME' => '',
    'ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME' => '',
  )
end

widget.build_configurations.each do |c|
  c.build_settings.merge!(common)
  c.build_settings.merge!(
    'PRODUCT_NAME' => '$(TARGET_NAME)',
    'PRODUCT_BUNDLE_IDENTIFIER' => '$(WAKELOCK_BUNDLE_ID).widget',
    'INFOPLIST_FILE' => 'WakeLockWidget/Info.plist',
    'INFOPLIST_KEY_CFBundleDisplayName' => 'WakeLock Widget',
    'SKIP_INSTALL' => 'YES',
    'APPLICATION_EXTENSION_API_ONLY' => 'YES',
    'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks',
  )
end

# Embed the widget extension in the app.
app.add_dependency(widget)
embed = app.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
build_file = embed.add_file_reference(widget.product_reference, true)
build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

project.save

# Shared scheme so "Run" works immediately.
scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(app, nil, launch_target: true)
scheme.save_as(PROJECT_PATH, 'WakeLock', true)

puts "Generated #{PROJECT_PATH}"
