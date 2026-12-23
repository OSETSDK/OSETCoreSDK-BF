Pod::Spec.new do |s|
  s.name         = "OSETCoreSDK-BF"
  s.version      = "7.0.4.9"
  s.summary      = "OSET iOS 广告 SDK"
  s.description  = <<-DESC
                      支持开屏、信息流、插屏和激励视频广告，提供加载、展示及交互回调。
                    DESC
  s.homepage     = "https://github.com/OSETSDK/OSETCoreSDK-BF"
  s.license      = { :type => "MIT", :file => "LICENSE" }
  s.author       = { 'shenshi' => 'yaohaofei@shenshiads.com' }
  
  # 设置最低支持版本
  s.ios.deployment_target = '13.0'
  s.static_framework = true
  # 源文件配置
  s.source       = {
    :git => 'https://github.com/OSETSDK/OSETCoreSDK-BF.git',
    :tag => s.version.to_s
  }
  
  s.source_files = 'OSETCoreToGMAdapter-BF/**/*.{h,m}'
  s.private_header_files = 'OSETCoreToGMAdapter-BF/OSETGmAdapterSupport.h'

  # 系统框架依赖
  s.frameworks = "Foundation", "UIKit", "AdSupport", "CoreTelephony", "StoreKit", "SystemConfiguration"
  
  # 资源文件
  # Swift版本设置
  s.swift_version = '5.0'
  
  s.dependency 'OSETCoreAd', '>= 7.0.4.9'
  s.dependency 'Ads-CN/BUAdSDK'
  s.dependency 'Ads-CN/CSJMediation'
  s.dependency 'AdSetQDBAdapter', '>= 2.0.2.2'
  s.dependency 'AdSetQDFAdapter', '>= 2.0.1.8'
end
