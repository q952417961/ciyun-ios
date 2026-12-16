source 'https://cdn.cocoapods.org/'

platform :ios, '15.0'

target 'LinkPlay' do
  # MobileVLCKit 自带 vendored framework，use_frameworks! 是官方推荐用法
  use_frameworks!
  pod 'MobileVLCKit', '~> 3.6'
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
    end
  end
end
