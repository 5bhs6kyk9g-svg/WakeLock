#!/usr/bin/env ruby
# Adds every Direction 2 Swift file to WakeLock.xcodeproj (app target), modelled on
# scripts/add_home_v12_to_project.rb. Idempotent: running it twice changes nothing.
#
# Later phases just drop files anywhere under
#   WakeLock/D2/**        (SwiftUI: design system, shell, screens)
#   Shared/Core/D2/**     (pure, Linux-testable view-state logic)
# and re-run:
#   gem install xcodeproj && ruby scripts/add_d2_to_project.rb
#
# It also removes references (and build files) for D2 files that no longer exist on disk, so a
# rename or delete under those folders doesn't leave a dangling reference.
require 'xcodeproj'

ROOT = File.expand_path('..', __dir__)
D2_DIRS = %w[WakeLock/D2 Shared/Core/D2].freeze

project = Xcodeproj::Project.open(File.join(ROOT, 'WakeLock.xcodeproj'))
app = project.targets.find { |t| t.name == 'WakeLock' } or abort('no app target')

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

added = 0
removed = 0

# 1. Remove stale references inside the D2 groups.
D2_DIRS.each do |dir|
  next unless File.directory?(File.join(ROOT, dir))
  group = group_at(project, dir)
  group.recursive_children.select { |c| c.is_a?(Xcodeproj::Project::Object::PBXFileReference) }.each do |ref|
    next if File.exist?(ref.real_path.to_s)
    ref.build_files.each { |bf| bf.remove_from_project }
    ref.remove_from_project
    removed += 1
  end
end

# 2. Add every Swift file under the D2 folders to the app target.
D2_DIRS.each do |dir|
  Dir.glob(File.join(ROOT, dir, '**', '*.swift')).sort.each do |abs|
    rel = abs.sub("#{ROOT}/", '')
    ref = file_ref(project, rel)
    next if app.source_build_phase.files_references.include?(ref)
    app.source_build_phase.add_file_reference(ref, true)
    added += 1
  end
end

project.save
puts "WakeLock.xcodeproj updated (Direction 2): #{added} added, #{removed} stale removed."
