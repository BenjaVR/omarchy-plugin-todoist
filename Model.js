function text(value) {
  return String(value || "").trim()
}

function parsePayload(raw) {
  try {
    var payload = JSON.parse(String(raw || ""))
    if (!payload || payload.ok !== true || !Array.isArray(payload.days)) {
      return {
        ok: false,
        error: text(payload && payload.error) || "Could not load Todoist tasks",
        days: []
      }
    }
    return {
      ok: true,
      error: "",
      days: payload.days,
      taskCount: Number(payload.taskCount || 0),
      user: {
        name: text(payload.user && payload.user.name),
        email: text(payload.user && payload.user.email)
      }
    }
  } catch (error) {
    return { ok: false, error: "Todoist returned invalid data", days: [] }
  }
}

function priorityColor(priority, foreground, dim, urgent) {
  var value = Number(priority || 1)
  if (value >= 4) return urgent
  if (value === 3) return "#eb8909"
  if (value === 2) return "#246fe0"
  return dim || foreground
}

if (typeof module !== "undefined") {
  module.exports = {
    parsePayload: parsePayload,
    priorityColor: priorityColor
  }
}
