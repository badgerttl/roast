# Manage power assertions in Brew

Overlapping app rules and timers can request different protections. Use IOKit directly so each protection can be released independently when its last requester ends. This avoids tracking child caffeinate processes but makes Brew responsible for power-source checks and assertion failures.
