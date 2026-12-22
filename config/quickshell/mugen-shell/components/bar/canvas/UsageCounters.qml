import QtQuick

QtObject {
    property int cpuPercent: -1
    property int ramPercent: -1
    property real previousTotal: -1
    property real previousIdle: 0

    function readCpu(text: string) {
        // The first eight counters on the aggregate line already include guest
        // time in user and nice. Treat idle and I/O wait as time off CPU.
        const fields = /^cpu\s+(.+)$/m.exec(text)
        const ticks = fields ? fields[1].trim().split(/\s+/) : []
        let total = 0
        for (let i = 0; i < 8; ++i) total += Number(ticks[i])
        if (!Number.isFinite(total)) {
            previousTotal = -1
            cpuPercent = -1
            return
        }

        const idle = Number(ticks[3]) + Number(ticks[4])
        const elapsed = total - previousTotal
        const busy = elapsed - (idle - previousIdle)
        cpuPercent = previousTotal < 0 || elapsed <= 0 ? -1
            : Math.round(100 * Math.max(0, Math.min(1, busy / elapsed)))
        previousTotal = total
        previousIdle = idle
    }

    function readRam(text: string) {
        const total = /^MemTotal:\s+(\d+)/m.exec(text)
        const available = /^MemAvailable:\s+(\d+)/m.exec(text)
        const size = total ? Number(total[1]) : 0
        const free = available ? Number(available[1]) : -1
        ramPercent = size > 0 && free >= 0 && free <= size ? Math.round(100 * (size - free) / size) : -1
    }
}
