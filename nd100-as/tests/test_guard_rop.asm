# FLAGS: -u
# Guard: register operations with every modifier except CM2.
# These words must stay as they are.
.text
copy cm1 sa da
radd ad1 sa dx
radd adc sa da
copy cm1 ad1 sa da
copy cm1 adc sa da
radd cm1 adc sd dd
swap cld sa dd
swap cm1 sa dt
rand cm1 sx dt
rexo cld sb dl
rora cm1 cld sp dd
rclr ad1 dx
rclr cm1 db
rinc dp
rdcr dl
rsub st db
exr sa
exit
