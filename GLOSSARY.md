# Brew

Brew keeps a Mac awake on demand or while selected apps are running.

## Language

**Indefinite session**:
A request to keep the Mac awake until the user stops it.
_Avoid_: Permanent mode

**Timer**:
A request to keep the Mac awake for a chosen duration.
_Avoid_: Alarm

**App rule**:
A preference to keep the Mac awake while a selected app is running, including when hidden or minimized.
_Avoid_: App timer

**Keep Display On**:
An option to prevent the display from sleeping while the Mac is kept awake.
_Avoid_: Keep Awake

**Manual session**:
An **indefinite session** or a **timer** started by the user.
_Avoid_: Manual rule

**Active reason**:
A **manual session** or **app rule** currently asking Brew to keep the Mac awake.
_Avoid_: Trigger

**Suppressed rule**:
An **app rule** temporarily ignored after a manual stop until the app relaunches or the user resumes automation.
_Avoid_: Disabled rule

**Battery protection**:
A user-selected power policy that can temporarily suspend Brew's keep-awake behavior.
_Avoid_: Low Power Mode
