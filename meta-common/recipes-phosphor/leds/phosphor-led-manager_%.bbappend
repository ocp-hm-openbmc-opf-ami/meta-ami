FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI += "\
           file://0001-Fix-for-LED-Coverity-issue.patch \
           file://002-Fix-Coverity-issue-CID-209783.patch \ 
           "
