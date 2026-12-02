import Cocoa
import Darwin

struct ProcessSample {
  let pid: Int32
  let birthSeconds: UInt64
  let birthMicroseconds: UInt64
  let bytes: UInt64
  let cpuSeconds: Double?
  let sampledAt: Double

  func cpuPercent(since previous: ProcessSample?) -> Double? {
    guard let previous, pid == previous.pid,
      birthSeconds == previous.birthSeconds, birthMicroseconds == previous.birthMicroseconds,
      let cpuSeconds, let oldCPU = previous.cpuSeconds,
      sampledAt > previous.sampledAt, cpuSeconds >= oldCPU
    else { return nil }
    // One fully occupied core is 100%; do not divide by the core count or cap at 100.
    return (cpuSeconds - oldCPU) / (sampledAt - previous.sampledAt) * 100
  }
}

// CPU totals and RSS arrive in the same kernel response. No per-thread enumeration.
enum WorkerUsage {
  // proc_taskinfo CPU totals are native Mach ticks, including under Rosetta.
  // hw.tbfrequency avoids assuming Intel's 1 GHz timebase on Apple Silicon.
  private static let ticksPerSecond: Double? = {
    var frequency: UInt64 = 0
    var size = MemoryLayout<UInt64>.size
    guard sysctlbyname("hw.tbfrequency", &frequency, &size, nil, 0) == 0,
      frequency > 0
    else { return nil }
    return Double(frequency)
  }()

  static func sample(pid: Int32, parent: Int32) -> ProcessSample? {
    guard pid > 0, parent > 0 else { return nil }
    var identity = proc_bsdinfo()
    let identitySize = Int32(MemoryLayout<proc_bsdinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &identity, identitySize) == identitySize,
      identity.pbi_ppid == UInt32(parent)
    else { return nil }
    var usage = proc_taskinfo()
    let usageSize = Int32(MemoryLayout<proc_taskinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &usage, usageSize) == usageSize else { return nil }
    let cpu = ticksPerSecond.map {
      (Double(usage.pti_total_user) + Double(usage.pti_total_system)) / $0
    }
    return ProcessSample(
      pid: pid, birthSeconds: identity.pbi_start_tvsec,
      birthMicroseconds: identity.pbi_start_tvusec, bytes: usage.pti_resident_size,
      cpuSeconds: cpu, sampledAt: Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9)
  }
}

// No timer exists while paused. The callback is also guarded against a queued tick.
final class UsagePoller {
  private var timer: Timer?
  private let interval: TimeInterval
  private let sample: () -> Void
  var isActive: Bool { timer != nil }

  init(interval: TimeInterval = 5, sample: @escaping () -> Void) {
    self.interval = interval
    self.sample = sample
  }

  func setActive(_ active: Bool) {
    guard active != isActive else { return }
    if active {
      let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
        guard let self, self.isActive else { return }
        self.sample()
      }
      timer.tolerance = min(0.5, interval / 10)
      self.timer = timer
      RunLoop.main.add(timer, forMode: .common)
      sample()
    } else {
      timer?.invalidate()
      timer = nil
    }
  }

  deinit { timer?.invalidate() }
}

struct UsageReading {
  let sample: ProcessSample
  let cpuPercent: Double?
  var pid: Int32 { sample.pid }
  var bytes: UInt64 { sample.bytes }
}

extension Launcher {
  var canSampleUsage: Bool {
    guard let window else { return false }
    return !quitting && window.isVisible && !window.isMiniaturized && !NSApp.isHidden
      && window.occlusionState.contains(.visible)
  }

  func updateUsagePolling() {
    let active = canSampleUsage
    if active != usagePoller.isActive {
      // Never average CPU over time spent hidden, including the first tick on resume.
      cpuBaselines.removeAll()
    }
    usagePoller.setActive(active)
  }

  func sampleUsage() {
    guard canSampleUsage, let process, process.isRunning else { return }
    var readings: [String: UsageReading] = [:]
    for notebook in notebooks {
      if let pid = notebook.pid,
        let sample = WorkerUsage.sample(pid: pid, parent: process.processIdentifier)
      {
        readings[notebook.id] = UsageReading(
          sample: sample,
          cpuPercent: sample.cpuPercent(since: cpuBaselines[notebook.id]))
      }
    }
    cpuBaselines = readings.mapValues(\.sample)
    usageReadings = readings
    updateUsageLabels()
  }

  func updateUsageLabels() {
    for notebook in notebooks {
      guard let field = usageLabels[notebook.id] else { continue }
      if let reading = usageReadings[notebook.id], reading.pid == notebook.pid {
        field.stringValue =
          "· " + ByteCountFormatter.string(fromByteCount: Int64(reading.bytes), countStyle: .memory)
          + " · CPU " + (reading.cpuPercent.map { String(format: "%.0f%%", $0) } ?? "—")
        field.isHidden = false
      } else {
        field.stringValue = ""
        field.isHidden = true
      }
    }
  }

  func windowDidChangeOcclusionState(_ notification: Notification) { updateUsagePolling() }
  func windowDidMiniaturize(_ notification: Notification) { updateUsagePolling() }
  func windowDidDeminiaturize(_ notification: Notification) { updateUsagePolling() }
  func windowWillClose(_ notification: Notification) { usagePoller.setActive(false) }
  func applicationDidHide(_ notification: Notification) { updateUsagePolling() }
  func applicationDidUnhide(_ notification: Notification) { updateUsagePolling() }
}
