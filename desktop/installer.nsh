; Autorise Notily à recevoir le téléphone sur le réseau local (pare-feu Windows).
!macro customInstall
  ; Ancienne règle, du temps où l'appli s'appelait Plume.
  nsExec::Exec 'netsh advfirewall firewall delete rule name="Plume"'
  nsExec::Exec 'netsh advfirewall firewall delete rule name="Notily"'
  nsExec::Exec 'netsh advfirewall firewall add rule name="Notily" dir=in action=allow program="$INSTDIR\Notily.exe" enable=yes profile=any'
!macroend

!macro customUnInstall
  nsExec::Exec 'netsh advfirewall firewall delete rule name="Notily"'
!macroend
