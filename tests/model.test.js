const assert = require("node:assert/strict")
const Model = require("../Model.js")

const valid = Model.parsePayload('{"ok":true,"days":[],"taskCount":3,"user":{"name":"Maria","email":"maria@example.com"}}')
assert.equal(valid.ok, true)
assert.equal(valid.taskCount, 3)
assert.equal(valid.user.name, "Maria")
assert.equal(valid.user.email, "maria@example.com")

const invalid = Model.parsePayload("not json")
assert.equal(invalid.ok, false)
assert.equal(invalid.error, "Todoist returned invalid data")

assert.equal(Model.priorityColor(4, "white", "grey", "red"), "red")
assert.equal(Model.priorityColor(2, "white", "grey", "red"), "#246fe0")
