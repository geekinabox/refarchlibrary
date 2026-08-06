description: Custom Planning Mode with specific directory edit access
mode: primary
permission:
  edit:
    "**/plans/**": "allow"                   # Allow edits in the plans/ folder
    "*architecture*.md": "allow"          # Allow edits to spec files
    "*": "deny"                           # Block edits everywhere else
  bash: deny                              # Prevent bash executions in plan mode