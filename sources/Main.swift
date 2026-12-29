//
//  Main.swift
//  Squirrel
//
//  Created by Leo Liu on 5/10/24.
//

import Foundation
import InputMethodKit

@main
struct SquirrelApp {
  static let userDir = if let pwuid = getpwuid(getuid()) {
    URL(fileURLWithFileSystemRepresentation: pwuid.pointee.pw_dir, isDirectory: true, relativeTo: nil).appending(components: "Library", "Rime")
  } else {
    try! FileManager.default.url(for: .libraryDirectory, in: .userDomainMask, appropriateFor: nil, create: false).appendingPathComponent("Rime", isDirectory: true)
  }
  // 用运行中 bundle 自己的路径注册输入源：装到 /Library/Input Methods 后即为此处
  static let appDir = Bundle.main.bundleURL
  static let logDir = FileManager.default.temporaryDirectory.appending(component: "rime.kekewubi", directoryHint: .isDirectory)

  // swiftlint:disable:next cyclomatic_complexity
  static func main() {
    let rimeAPI: RimeApi_stdbool = rime_get_api_stdbool().pointee

    let handled = autoreleasepool {
      let installer = SquirrelInstaller()
      let args = CommandLine.arguments
      if args.count > 1 {
        switch args[1] {
        case "--quit":
          let bundleId = Bundle.main.bundleIdentifier!
          let runningSquirrels = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId)
          runningSquirrels.forEach { $0.terminate() }
          return true
        case "--reload":
          DistributedNotificationCenter.default().postNotificationName(.init("SquirrelReloadNotification"), object: nil)
          return true
        case "--register-input-source", "--install":
          installer.register()
          return true
        case "--enable-input-source":
          if args.count > 2 {
            let modes = args[2...].map { SquirrelInstaller.InputMode(rawValue: $0) }.compactMap { $0 }
            if !modes.isEmpty {
              installer.enable(modes: modes)
              return true
            }
          }
          installer.enable()
          return true
        case "--disable-input-source":
          if args.count > 2 {
            let modes = args[2...].map { SquirrelInstaller.InputMode(rawValue: $0) }.compactMap { $0 }
            if !modes.isEmpty {
              installer.disable(modes: modes)
              return true
            }
          }
          installer.disable()
          return true
        case "--select-input-source":
          if args.count > 2, let mode = SquirrelInstaller.InputMode(rawValue: args[2]) {
            installer.select(mode: mode)
          } else {
            installer.select()
          }
          return true
        case "--build":
          // 无界面环境（CI）里发系统通知没意义，还可能因为没有图形会话而报错，用环境变量关掉
          let headlessBuild = ProcessInfo.processInfo.environment["KEKE_HEADLESS_BUILD"] != nil
          if !headlessBuild {
            // Notification
            SquirrelApplicationDelegate.showMessage(msgText: NSLocalizedString("deploy_update", comment: ""))
          }
          // Build all schemas in current directory
          var builderTraits = RimeTraits.rimeStructInit()
          // 与正常启动时的 setupRime 保持一致：共享目录取 app 内 SharedSupport，
          // 用户目录取 ~/Library/Rime。否则 --build 会落到 librime 的默认目录，
          // 编译出来的 *.bin 不在用户会用到的地方（CI 自检也依赖这一点）。
          if let sharedDir = Bundle.main.sharedSupportPath {
            builderTraits.setCString(sharedDir, to: \.shared_data_dir)
          }
          try? FileManager.default.createDirectory(at: SquirrelApp.userDir, withIntermediateDirectories: true)
          try? FileManager.default.createDirectory(at: SquirrelApp.logDir, withIntermediateDirectories: true)
          builderTraits.setCString(SquirrelApp.userDir.path(), to: \.user_data_dir)
          builderTraits.setCString(SquirrelApp.logDir.path(), to: \.log_dir)
          builderTraits.setCString("KeKeWuBi", to: \.distribution_code_name)
          builderTraits.setCString("可可五笔", to: \.distribution_name)
          builderTraits.setCString("rime.kekewubi-builder", to: \.app_name)
          print("[build] shared=\(builderTraits.shared_data_dir.map { String(cString: $0) } ?? "nil") "
                + "user=\(builderTraits.user_data_dir.map { String(cString: $0) } ?? "nil") "
                + "log=\(builderTraits.log_dir.map { String(cString: $0) } ?? "nil")")
          rimeAPI.setup(&builderTraits)
          rimeAPI.deployer_initialize(nil)
          let deployed = rimeAPI.deploy()
          print("[build] deploy -> \(deployed)")
          return true
        case "--sync":
          DistributedNotificationCenter.default().postNotificationName(.init("SquirrelSyncNotification"), object: nil)
          return true
        case "--help":
          print(helpDoc)
          return true
        default:
          break
        }
      }
      return false
    }
    if handled {
      return
    }

    autoreleasepool {
      // find the bundle identifier and then initialize the input method server
      let main = Bundle.main
      let connectionName = main.object(forInfoDictionaryKey: "InputMethodConnectionName") as! String
      _ = IMKServer(name: connectionName, bundleIdentifier: main.bundleIdentifier!)
      // load the bundle explicitly because in this case the input method is a
      // background only application
      let app = NSApplication.shared
      let delegate = SquirrelApplicationDelegate()
      app.delegate = delegate
      app.setActivationPolicy(.accessory)

      // opencc will be configured with relative dictionary paths
      FileManager.default.changeCurrentDirectoryPath(main.sharedSupportPath!)

      if NSApp.squirrelAppDelegate.problematicLaunchDetected() {
        print("Problematic launch detected!")
        let args = ["Problematic launch detected! 可可五笔 may be suffering a crash due to improper configuration. Revert previous modifications to see if the problem recurs."]
        let task = Process()
        task.executableURL = "/usr/bin/say".withCString { dir in
          URL(fileURLWithFileSystemRepresentation: dir, isDirectory: false, relativeTo: nil)
        }
        task.arguments = args
        try? task.run()
      } else {
        NSApp.squirrelAppDelegate.setupRime()
        NSApp.squirrelAppDelegate.startRime(fullCheck: false)
        NSApp.squirrelAppDelegate.loadSettings()
        print("可可五笔 reporting!")
      }

      // finally run everything
      app.run()
      print("可可五笔 is quitting...")
      rimeAPI.finalize()
    }
    return
  }

  static let helpDoc = """
Supported arguments:
Perform actions:
  --quit                     quit all 可可五笔 processes
  --reload                   deploy
  --sync                     sync user data
  --build                    build all schemas in current directory
Install 可可五笔:
  --install, --register-input-source    register input source
  --enable-input-source [source id...]  input source list optional
  --disable-input-source [source id...] input source list optional
  --select-input-source [source id]     input source optional
"""
}
