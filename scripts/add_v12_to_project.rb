#!/usr/bin/env ruby
# Adds the v1.2 commitments + Desk Lock files and the DeviceActivity monitor extension to the
# release-candidate WakeLock.xcodeproj (design/signature), with the xcodeproj gem.
#
# scripts/generate_project.rb is out of date (it predates the Signature redesign), so the
# project is edited in place instead. Idempotent: running it twice changes nothing.
#   gem install xcodeproj && ruby scripts/add_v12_to_project.rb
require 'xcodeproj'

ROOT = File.expand_path('..', __dir__)
project = Xcodeproj::Project.open(File.join(ROOT, 'WakeLock.xcodeproj'))
app = project.targets.find { |t| t.name == 'WakeLock' } or abort('no app target')
widget = project.targets.find { |t| t.name == 'WakeLockWidget' } or abort('no widget target')
IOS = app.build_configurations.first.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] || '26.1'

def group_at(project, path)
  path.split('/').inject(project.main_group) do |g, name|
    g.children.find { |c| c.is_a?(Xcodeproj::Project::Object::PBXGroup) && (c.path == name || c.display_name == name) } ||
      g.new_group(name, name)
  end
end

def file_ref(project, rel)
  dir, name = File.split(rel)
  g = group_at(project, dir)
  g.files.find { |f| f.path == name } || g.new_reference(name)
end

def add_source(project, target, rel)
  abort("missing #{rel}") unless File.exist?(File.join(ROOT, rel))
  ref = file_ref(project, rel)
  target.source_build_phase.add_file_reference(ref, true)
end

def add_resource(project, target, rel)
  abort("missing #{rel}") unless File.exist?(File.join(ROOT, rel))
  ref = file_ref(project, rel)
  target.resources_build_phase.add_file_reference(ref, true)
end

# --- App target -------------------------------------------------------------------------
%w[
  Shared/Core/DeskLock.swift
  Shared/Core/Adherence.swift
  Shared/Core/SleepTarget.swift
  Shared/Core/EngineRules.swift
  Shared/DeskCheckIntent.swift
  Shared/Blocking/BlockingShared.swift
  WakeLock/Desk/DeskStore.swift
  WakeLock/Desk/DeskLAN.swift
  WakeLock/Desk/AlarmEngine+Desk.swift
  WakeLock/Desk/DeskViews.swift
  WakeLock/Sleep/AlarmEngine+Sleep.swift
  WakeLock/Sleep/HealthSleep.swift
  WakeLock/Sleep/BlockingManager.swift
  WakeLock/Sleep/SleepWheel.swift
  WakeLock/Sleep/AdherenceView.swift
  WakeLock/Sleep/SleepSettingsViews.swift
  WakeLock/Views/CommitmentsPreview.swift
  WakeLock/Dev/AlarmEngine+LimitProbe.swift
].each { |f| add_source(project, app, f) }
add_resource(project, app, 'WakeLock/Sounds/alert_audible.caf')

# The widget runs the alarm buttons' LiveActivityIntents too (Apple's pattern).
add_source(project, widget, 'Shared/DeskCheckIntent.swift')

# Entitlements stay opt-in through Config/Signing.xcconfig (empty = no capabilities).
app.build_configurations.each do |c|
  c.build_settings['CODE_SIGN_ENTITLEMENTS'] = '$(WAKELOCK_APP_ENTITLEMENTS)'
end
%w[Config/WakeLock.entitlements Config/ActivityMonitor.entitlements].each { |f| file_ref(project, f) }

# --- DeviceActivity monitor extension -------------------------------------------------------
monitor = project.targets.find { |t| t.name == 'WakeLockActivityMonitor' }
unless monitor
  monitor = project.new_target(:app_extension, 'WakeLockActivityMonitor', :ios, IOS)
  monitor.build_configurations.each do |c|
    s = c.build_settings
    s['PRODUCT_BUNDLE_IDENTIFIER'] = '$(WAKELOCK_BUNDLE_ID).activitymonitor'
    s['INFOPLIST_FILE'] = 'WakeLockActivityMonitor/Info.plist'
    s['GENERATE_INFOPLIST_FILE'] = 'YES'
    s['INFOPLIST_KEY_CFBundleDisplayName'] = 'WakeLock Bedtime'
    s['CODE_SIGN_ENTITLEMENTS'] = '$(WAKELOCK_MONITOR_ENTITLEMENTS)'
    s['CODE_SIGN_STYLE'] = 'Automatic'
    s['DEVELOPMENT_TEAM'] = '$(DEVELOPMENT_TEAM)'
    s['IPHONEOS_DEPLOYMENT_TARGET'] = IOS
    s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
    s['SWIFT_VERSION'] = '5.0'
    s['TARGETED_DEVICE_FAMILY'] = '1'
    s['SKIP_INSTALL'] = 'YES'
    s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  end
  app_cfg = app.build_configurations.first
  monitor.build_configurations.each do |c|
    c.build_settings['CURRENT_PROJECT_VERSION'] = app_cfg.build_settings['CURRENT_PROJECT_VERSION']
    c.build_settings['MARKETING_VERSION'] = app_cfg.build_settings['MARKETING_VERSION']
  end
  %w[FamilyControls ManagedSettings DeviceActivity].each do |fw|
    monitor.add_system_framework(fw)
  end
  # Embed in the app.
  app.add_dependency(monitor)
  embed = app.copy_files_build_phases.find { |p| p.symbol_dst_subfolder_spec == :plug_ins } ||
          app.new_copy_files_build_phase('Embed Foundation Extensions').tap { |p| p.symbol_dst_subfolder_spec = :plug_ins }
  bf = embed.add_file_reference(monitor.product_reference, true)
  bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
end
add_source(project, monitor, 'WakeLockActivityMonitor/ActivityMonitor.swift')
add_source(project, monitor, 'Shared/Blocking/BlockingShared.swift')
add_resource(project, monitor, 'WakeLockActivityMonitor/PrivacyInfo.xcprivacy')
file_ref(project, 'WakeLockActivityMonitor/Info.plist')

# Same base configuration (Signing.xcconfig) as the other targets.
base = app.build_configurations.first.base_configuration_reference
monitor.build_configurations.each { |c| c.base_configuration_reference ||= base } if base

project.save
puts "Targets: #{project.targets.map(&:name).join(', ')}"

# System frameworks: SDK-relative (not a fixed iPhoneOS26.x.sdk path), so any installed SDK works.
project = Xcodeproj::Project.open(File.join(ROOT, 'WakeLock.xcodeproj'))
project.files.select { |f| f.path.to_s.end_with?('.framework') && f.source_tree == 'DEVELOPER_DIR' }.each do |f|
  f.path = "System/Library/Frameworks/#{File.basename(f.path)}"
  f.source_tree = 'SDKROOT'
end
project.save
