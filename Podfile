# Uncomment the next line to define a global platform for your project
platform :ios, '17.0'

target 'Pure Pets' do
  use_frameworks!

  pod 'IQKeyboardManager'
 
  pod 'AFNetworking', '~> 4.0'
  pod 'SDWebImage', '5.21.7'
 
  pod 'Masonry'
 
  pod 'KVOController', '1.2.0'
  
  pod 'MMSCameraViewController',  '~> 1.4.0'
  pod 'GoogleMaps'
  pod 'lottie-ios_Oc'
  pod 'SSZipArchive'
  pod 'TOCropViewController'
  pod 'MDRadialProgress'
 


 
end


post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
      config.build_settings['ENABLE_USER_SCRIPT_SANDBOXING'] = 'NO'
      config.build_settings['CLANG_ALLOW_NON_MODULAR_INCLUDES_IN_FRAMEWORK_MODULES'] = 'YES'
      config.build_settings['CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER'] = 'NO'
      config.build_settings['ENABLE_MODULE_VERIFIER'] = 'NO'

      # Enable building for simulator
      config.build_settings['ONLY_ACTIVE_ARCH'] = 'YES'
      
      if config.name == 'Debug'
        config.build_settings['DEBUG_INFORMATION_FORMAT'] = 'dwarf-with-dsym'
        config.build_settings['STRIP_INSTALLED_PRODUCT'] = 'NO'
        config.build_settings['DEPLOYMENT_POSTPROCESSING'] = 'NO'
      end
      
      # Remove arm64 from excluded architectures for simulator
      if config.name.include?("SIMULATOR")
        config.build_settings['EXCLUDED_ARCHS[sdk=iphonesimulator*]'] = 'arm64'
      end
    end
  end

  installer.pods_project.build_configurations.each do |config|
    config.build_settings['CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER'] = 'NO'
    config.build_settings['ENABLE_MODULE_VERIFIER'] = 'NO'
  end

  # Xcode 27 diagnoses CocoaPods' generated quoted imports in framework
  # umbrella headers. Derive each real Clang module name from its module map,
  # then qualify every umbrella import with that module. This covers current
  # and future pods without disabling the app's compiler diagnostics.
  Dir.glob(File.join(installer.sandbox.root.to_s,
                     'Target Support Files',
                     '*',
                     '*.modulemap')).each do |module_map_path|
    module_map = File.read(module_map_path)
    module_name = module_map[/^\s*framework\s+module\s+([A-Za-z_][A-Za-z0-9_]*)\s*\{/, 1]
    umbrella_name = module_map[/^\s*umbrella\s+header\s+"([^"]+)"/, 1]
    next unless module_name && umbrella_name

    umbrella_path = File.join(File.dirname(module_map_path), umbrella_name)
    next unless File.file?(umbrella_path)

    content = File.read(umbrella_path)
    patched = content.gsub(/^([ \t]*#import[ \t]+)"([^"]+)"/) do
      "#{Regexp.last_match(1)}<#{module_name}/#{Regexp.last_match(2)}>"
    end
    File.write(umbrella_path, patched) if patched != content
  end

  # Xcode's module verifier also checks every exported public header, not
  # just the generated umbrella. Use the umbrella's exported header list as
  # the source of truth and qualify same-module quoted imports throughout
  # those public headers. This covers Masonry and future CocoaPods frameworks.
  Dir.glob(File.join(installer.sandbox.root.to_s,
                     'Target Support Files',
                     '*',
                     '*.modulemap')).each do |module_map_path|
    module_map = File.read(module_map_path)
    module_name = module_map[/^\s*framework\s+module\s+([A-Za-z_][A-Za-z0-9_]*)\s*\{/, 1]
    umbrella_name = module_map[/^\s*umbrella\s+header\s+"([^"]+)"/, 1]
    next unless module_name && umbrella_name

    umbrella_path = File.join(File.dirname(module_map_path), umbrella_name)
    next unless File.file?(umbrella_path)

    exported_headers = File.read(umbrella_path)
                           .scan(/^\s*#import\s+<#{Regexp.escape(module_name)}\/([^>]+)>/)
                           .flatten
    next if exported_headers.empty?

    exported_names = exported_headers.map { |header| File.basename(header) }
    pod_root = File.join(installer.sandbox.root.to_s,
                         File.basename(File.dirname(module_map_path)))
    Dir.glob(File.join(pod_root, '**', '*.h')).each do |header_path|
      next unless exported_names.include?(File.basename(header_path))

      content = File.binread(header_path)
      patched = content.gsub(/^([ \t]*#import[ \t]+)"([^"]+)"/n) do
        imported_header = Regexp.last_match(2)
        if exported_names.include?(File.basename(imported_header))
          "#{Regexp.last_match(1)}<#{module_name}/#{File.basename(imported_header)}>"
        else
          Regexp.last_match(0)
        end
      end
      if patched != content
        original_mode = File.stat(header_path).mode
        File.chmod(original_mode | 0200, header_path)
        File.binwrite(header_path, patched)
        File.chmod(original_mode, header_path)
      end
    end
  end

  # Xcode's module verifier rejects @import in this legacy Lottie umbrella header
  # because the verifier parses it without -fmodules. Foundation is a system
  # framework; use its canonical header import, which works with and without modules.
  lottie_header = File.join(installer.sandbox.root.to_s,
                            'lottie-ios_Oc',
                            'oc 版本代码',
                            'lottie-ios',
                            'Classes',
                            'PublicHeaders',
                            'Lottie.h')
  if File.file?(lottie_header)
    content = File.binread(lottie_header)
    patched = content.gsub(
      /#if __has_feature\(modules\)\r?\n@import Foundation;\r?\n#else\r?\n#import <Foundation\/Foundation.h>\r?\n#endif/m,
      '#import <Foundation/Foundation.h>')
    if patched != content
      original_mode = File.stat(lottie_header).mode
      File.chmod(original_mode | 0200, lottie_header)
      File.binwrite(lottie_header, patched)
      File.chmod(original_mode, lottie_header)
    end
  end

  # Fix AFNetworking private header error: remove #import <netinet6/in6.h> from all implementation files
  af_dir = File.join(installer.sandbox.root.to_s, 'AFNetworking', 'AFNetworking')
  if Dir.exist?(af_dir)
    Dir.glob(File.join(af_dir, '*.m')).each do |file_path|
      content = File.read(file_path)
      patched = content.gsub(%r{^#import\s+<netinet6/in6\.h>\s*\n}, '')
      File.write(file_path, patched) if patched != content
    end
  end

  # TOCropViewController's iOS 26 toolbar uses an unavailable clear-glass
  # factory. Keep the pod checkout aligned with UIKit's supported glass API.
  crop_toolbar_path = File.join(installer.sandbox.root.to_s,
                                'TOCropViewController',
                                'Objective-C',
                                'TOCropViewController',
                                'Views',
                                'TOCropToolbar.m')
  if File.file?(crop_toolbar_path)
    content = File.read(crop_toolbar_path)
    patched = content.gsub('clearGlassButtonConfiguration', 'glassButtonConfiguration')
    File.write(crop_toolbar_path, patched) if patched != content
  end

  # Xcode's external DerivedData volume can reject rsync's temporary-file
  # rename during both framework and XCFramework copy phases. In-place copy
  # avoids that cross-volume temporary-file path for CocoaPods scripts.
  copy_scripts = Dir.glob(File.join(installer.sandbox.root.to_s,
                                    'Target Support Files',
                                    '**',
                                    '*-frameworks.sh')) +
                 Dir.glob(File.join(installer.sandbox.root.to_s,
                                    'Target Support Files',
                                    '**',
                                    '*-xcframeworks.sh'))
  copy_scripts.each do |script_path|
    next unless File.file?(script_path)

    content = File.read(script_path)
    patched = content.gsub('rsync --delete -av ', 'rsync --inplace --delete -av ')
                     .gsub('rsync -auv "${SWIFT_STDLIB_PATH}/${lib}" "${destination}"',
                           'rsync --inplace -auv "${SWIFT_STDLIB_PATH}/${lib}" "${destination}"')

    next if patched == content
    File.write(script_path, patched)
  end
end

