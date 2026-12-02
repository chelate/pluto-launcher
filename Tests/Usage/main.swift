import Cocoa
import Darwin

func uptime() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }
if CommandLine.arguments.contains("--worker") {
  let memory = malloc(64 * 1024 * 1024)!
  memset(memory, 1, 64 * 1024 * 1024)
  let group = DispatchGroup()
  FileHandle.standardOutput.write(Data("ready\n".utf8))
  // Keep the main thread waiting while two background threads consume CPU.
  for _ in 0..<2 {
    group.enter()
    Thread.detachNewThread {
      let deadline = uptime() + 2.5
      while uptime() < deadline {}
      group.leave()
    }
  }
  group.wait()
  var usage = rusage()
  getrusage(RUSAGE_SELF, &usage)
  let seconds =
    Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
    + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
  FileHandle.standardOutput.write(Data("\(seconds)\n".utf8))
  sleep(30)
  free(memory)
  exit(0)
}
let child = Process()
child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
child.arguments = ["--worker"]
let pipe = Pipe()
child.standardOutput = pipe
try child.run()
defer {
  if child.isRunning {
    child.terminate()
    child.waitUntilExit()
  }
}
_ = pipe.fileHandleForReading.availableData
let first = WorkerUsage.sample(pid: child.processIdentifier, parent: getpid())!
assert(first.bytes >= 64 * 1024 * 1024)
assert(first.cpuPercent(since: nil) == nil)
Thread.sleep(forTimeInterval: 1.2)
let second = WorkerUsage.sample(pid: child.processIdentifier, parent: getpid())!
let percent = second.cpuPercent(since: first)!
assert(percent > 110 && percent < 260, "Two-thread CPU: \(percent)%")
let reference = Double(
  String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self).trimmingCharacters(
    in: .whitespacesAndNewlines))!
let finishedThreads = WorkerUsage.sample(pid: child.processIdentifier, parent: getpid())!
assert(
  abs(finishedThreads.cpuSeconds! - reference) < 0.15,
  "Kernel CPU total must agree with getrusage, including terminated threads")
assert(WorkerUsage.sample(pid: child.processIdentifier, parent: -1) == nil)
assert(WorkerUsage.sample(pid: child.processIdentifier, parent: 1) == nil)
child.terminate()
child.waitUntilExit()
assert(WorkerUsage.sample(pid: child.processIdentifier, parent: getpid()) == nil)
print(
  "PASS: RSS, all-thread CPU \(Int(percent))%, timebase matches getrusage, completed threads, exited worker"
)

func snapshot(pid: Int32 = 1, birth: UInt64 = 1, cpu: Double, time: Double) -> ProcessSample {
  ProcessSample(
    pid: pid, birthSeconds: birth, birthMicroseconds: 0, bytes: 0,
    cpuSeconds: cpu, sampledAt: time)
}
let baseline = snapshot(cpu: 10, time: 20)
assert(snapshot(cpu: 22.5, time: 25).cpuPercent(since: baseline) == 250)
assert(snapshot(cpu: 10, time: 25).cpuPercent(since: baseline) == 0)
assert(snapshot(pid: 2, cpu: 22.5, time: 25).cpuPercent(since: baseline) == nil)
assert(snapshot(birth: 2, cpu: 22.5, time: 25).cpuPercent(since: baseline) == nil)
assert(snapshot(cpu: 9, time: 25).cpuPercent(since: baseline) == nil)
assert(snapshot(cpu: 11, time: 20).cpuPercent(since: baseline) == nil)
assert(snapshot(cpu: 50, time: 80).cpuPercent(since: nil) == nil)
print(
  "PASS: multicore percentage, idle CPU, first sample, PID reuse, counter reset, zero interval, fresh baseline after pause"
)

var samples = 0
let poller = UsagePoller(interval: 0.05) { samples += 1 }
assert(!poller.isActive)
poller.setActive(true)
assert(samples == 1)
RunLoop.main.run(until: Date().addingTimeInterval(0.18))
assert(samples >= 3)
poller.setActive(false)
let paused = samples
RunLoop.main.run(until: Date().addingTimeInterval(0.15))
assert(samples == paused && !poller.isActive)
poller.setActive(true)
assert(samples == paused + 1)
poller.setActive(true)
assert(samples == paused + 1)
poller.setActive(false)
print(
  "PASS: shared timer, no callbacks while paused, immediate baseline on resume, no duplicate timers"
)
