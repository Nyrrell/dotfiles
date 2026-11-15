# Généré par make gotify depuis gotify/config.toml.tpl + local.conf : ne pas modifier ici
[gotify]
url = "@GOTIFY_URL@"
token = "@GOTIFY_TOKEN@"

[notification]
# notifications intégrées désactivées : c'est gotify-notify qui les affiche (cliquables)
min_priority = 11

[action]
on_msg_command = "@HOME@/.local/bin/gotify-notify"
