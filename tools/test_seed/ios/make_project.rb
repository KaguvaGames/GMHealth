# Makes GMHealthSeed.xcodeproj (the seed app and the button presser) in the folder given: ruby make_project.rb <folder>
require 'xcodeproj'
src = File.expand_path(__dir__); out = ARGV[0]
p = Xcodeproj::Project.new(File.join(out, 'GMHealthSeed.xcodeproj'))
app = p.new_target(:application, 'GMHealthSeed', :ios, '18.0')
ui = p.new_target(:ui_test_bundle, 'StoreTests', :ios, '18.0')
app.add_file_references([p.new_file(File.join(src, 'Seed.swift'))])
ui.add_file_references([p.new_file(File.join(src, 'StoreTests.swift'))])
ui.add_dependency(app)
File.write(File.join(out, 'seed.entitlements'), "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist version=\"1.0\"><dict><key>com.apple.developer.healthkit</key><true/></dict></plist>\n")
common = { 'SWIFT_VERSION' => '5.0', 'GENERATE_INFOPLIST_FILE' => 'YES', 'CODE_SIGN_IDENTITY' => '-', 'CODE_SIGN_STYLE' => 'Manual', 'DEVELOPMENT_TEAM' => '',
           'SUPPORTED_PLATFORMS' => 'iphonesimulator', 'ENABLE_DEBUG_DYLIB' => 'NO', 'TARGETED_DEVICE_FAMILY' => '1' }
app.build_configurations.each { |c| c.build_settings.merge!(common).merge!('PRODUCT_BUNDLE_IDENTIFIER' => 'com.kaguva.gmhealthseed', 'PRODUCT_NAME' => 'GMHealthSeed',
    'CODE_SIGN_ENTITLEMENTS' => File.join(out, 'seed.entitlements'), 'INFOPLIST_KEY_UILaunchScreen_Generation' => 'YES',
    'INFOPLIST_KEY_NSHealthUpdateUsageDescription' => 'Made-up entries for a test.', 'INFOPLIST_KEY_NSHealthShareUsageDescription' => 'Made-up entries for a test.') }
ui.build_configurations.each { |c| c.build_settings.merge!(common).merge!('PRODUCT_BUNDLE_IDENTIFIER' => 'com.kaguva.gmhealthseed.tests', 'PRODUCT_NAME' => 'StoreTests', 'TEST_TARGET_NAME' => 'GMHealthSeed') }
p.root_object.attributes['TargetAttributes'] = { ui.uuid => { 'TestTargetID' => app.uuid } }
p.save
s = Xcodeproj::XCScheme.new
s.add_build_target(app); s.add_test_target(ui); s.set_launch_target(app)
s.save_as(p.path, 'GMHealthSeed')
