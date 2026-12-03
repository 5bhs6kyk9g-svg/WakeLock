#!/usr/bin/env ruby
# Generates DeskMac/WakeLockDesk.xcodeproj (macOS menu-bar companion). Separate from
# WakeLock.xcodeproj, which this script never touches. Re-run only if the Mac project breaks.
require 'xcodeproj'
root = File.expand_path('..', __dir__)
path = File.join(root, 'DeskMac/WakeLockDesk.xcodeproj')
p = Xcodeproj::Project.new(path)
t = p.new_target(:application, 'WakeLockDesk', :osx, '14.0')
g = p.main_group
%w[DeskMacApp.swift DeskMacViews.swift DeskState.swift DeskServer.swift].each { |f| t.add_file_references([g.new_reference(f)]) }
t.add_file_references([g.new_reference('../Shared/Core/DeskLock.swift')])
g.new_reference('Info.plist')
t.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_NAME'] = 'WakeLock Desk'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.wakelock.desk.mac74fca0'
  s['INFOPLIST_FILE'] = 'Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['MARKETING_VERSION'] = '0.1'
  s['CURRENT_PROJECT_VERSION'] = '1'
  s['SWIFT_VERSION'] = '5.0'
  s['MACOSX_DEPLOYMENT_TARGET'] = '14.0'
  s['DEVELOPMENT_TEAM'] = 'U3SZLD2NU2'
  s['CODE_SIGN_STYLE'] = 'Manual'
  s['CODE_SIGN_IDENTITY'] = 'Apple Development'
  s['PROVISIONING_PROFILE_SPECIFIER'] = ''
  s['ENABLE_HARDENED_RUNTIME'] = 'YES'
  s['COMBINE_HIDPI_IMAGES'] = 'YES'
  s['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = c.name == 'Debug' ? 'DEBUG' : ''
end
p.save
puts "wrote #{path}"
