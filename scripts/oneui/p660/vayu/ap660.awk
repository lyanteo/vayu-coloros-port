# hapus devicePort OUT A2DP & route ke "BT A2DP ..." dari modul primary; tambah include modul bluetooth sebelum </modules>
BEGIN{ st=0; rt=0; ndp=0; nrt=0; inc=0 }
{
  line=$0
  if (st==1) { if (line ~ /\/>[ \t]*$/) { st=0 } else if (line ~ />[ \t]*$/) { st=2 }; next }
  if (st==2) { if (line ~ /<\/devicePort>/) st=0; next }
  if (rt==1) { if (line ~ /\/>/) rt=0; next }
  if (line ~ /<devicePort[^>]*type="AUDIO_DEVICE_OUT_BLUETOOTH_A2DP(_HEADPHONES|_SPEAKER)?"/) {
    ndp++; print "        <!-- vayu-660: port A2DP offload dihapus -->"
    if (line ~ /\/>[ \t]*$/) st=0; else if (line ~ />[ \t]*$/) st=2; else st=1
    next }
  if (line ~ /<route[^>]*sink="BT A2DP (Out|Headphones|Speaker)"/) {
    nrt++; if (line !~ /\/>/) rt=1; next }
  if (line ~ /<\/modules>/ && !inc) {
    print "        <!-- vayu-660: modul A2DP software (HAL BT Samsung) -->"
    print "        <xi:include href=\"vayu_bt_audio_policy_configuration.xml\"/>"; inc=1 }
  print
}
END{ if (ndp!=3 || nrt!=3 || !inc || st!=0 || rt!=0) { print "ERR ndp=" ndp " nrt=" nrt " inc=" inc > "/dev/stderr"; exit 4 } }
