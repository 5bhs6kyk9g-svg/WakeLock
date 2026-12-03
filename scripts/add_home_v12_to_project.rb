#!/usr/bin/env ruby
# Adds the v1.2 Integrated Home files (docs/HOME_V12.md) to WakeLock.xcodeproj with the
# xcodeproj gem, following scripts/add_v12_to_project.rb. Idempotent: running it twice changes
# nothing.
#   gem install xcodeproj && ruby scripts/add_home_v12_to_project.rb
require 'xcodeproj'

ROOT = File.expand_path('..', __dir__)
project = Xcodeproj::Project.open(File.join(ROOT, 'WakeLock.xcodeproj'))
app = project.targets.find { |t| t.name == 'WakeLock' } or abort('no app target')
widget = project.targets.find { |t| t.name == 'WakeLockWidget' } or abort('no widget target')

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

# --- App target -------------------------------------------------------------------------
%w[
  Shared/Core/HoldToEnd.swift
  Shared/Core/BedtimeCountdown.swift
  Shared/BedtimeActivityAttributes.swift
  WakeLock/Sleep/BedtimeActivityController.swift
  WakeLock/Sleep/SleepSheets.swift
  WakeLock/Views/AppRouter.swift
  WakeLock/Views/HoldToEndPill.swift
  WakeLock/Views/HomeSleepViews.swift
].each { |f| add_source(project, app, f) }

# --- Widget extension: the bedtime countdown Live Activity ---------------------------------
%w[
  Shared/BedtimeActivityAttributes.swift
  WakeLockWidget/BedtimeCountdownLiveActivity.swift
].each { |f| add_source(project, widget, f) }

project.save
puts 'WakeLock.xcodeproj updated (Integrated Home v1.2).'
