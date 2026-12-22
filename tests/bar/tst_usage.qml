import QtQuick
import QtTest
import "../../config/quickshell/mugen-shell/components/bar/canvas" as Bar

TestCase {
    name: "BarUsage"

    Bar.UsageCounters { id: usage }

    function init() {
        usage.readCpu("")
        usage.readRam("")
    }

    function test_aggregateCpu() {
        usage.readCpu("cpu  100 0 0 100 0 0 0 0 0 0\ncpu0 1 2 3 4 5 6 7 8\n")
        compare(usage.cpuPercent, -1)
        // 25 busy, 70 idle, 5 iowait. Guest ticks are already counted.
        usage.readCpu("cpu  120 1 1 170 5 1 1 1 10 1\ncpu0 1 2 3 4 5 6 7 8\n")
        compare(usage.cpuPercent, 25)
        usage.readCpu("cpu  120 1 1 180 5 1 1 1")
        compare(usage.cpuPercent, 0)
        usage.readCpu("cpu  130 1 1 180 5 1 1 1")
        compare(usage.cpuPercent, 100)
    }

    function test_cpuBaseline() {
        usage.readCpu("cpu 1 0 0 8 0 0 0 0")
        usage.readCpu("cpu 1 0 0 8 0 0 0 0")
        compare(usage.cpuPercent, -1)
        usage.readCpu("cpu 0 0 0 1 0 0 0 0")
        compare(usage.cpuPercent, -1)
        usage.readCpu("")
        usage.readCpu("cpu 5 0 0 5 0 0 0 0")
        compare(usage.cpuPercent, -1)
    }

    function test_availableRam() {
        usage.readRam("MemTotal:  200 kB\nMemFree: 5 kB\nMemAvailable: 130 kB\n")
        compare(usage.ramPercent, 35)
        usage.readRam("MemTotal: 0 kB\nMemAvailable: 0 kB\n")
        compare(usage.ramPercent, -1)
        usage.readRam("MemTotal: 100 kB\n")
        compare(usage.ramPercent, -1)
    }
}
