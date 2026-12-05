const { applicationDidBecomeActive } = require('./cyl/index')

App({
  onHide() {
    this.wasHidden = true
  },
  onShow() {
    // Not at launch: only a return from the background is an activation.
    if (this.wasHidden) applicationDidBecomeActive()
    this.wasHidden = false
  },
})
