#!/bin/sh

set -eu

ROOT_DIR=$(git rev-parse --show-toplevel)
CHECKOUT_DIR="${ROOT_DIR}/.build/checkouts/containerization"

if [ ! -d "${CHECKOUT_DIR}" ]; then
	echo "containerization checkout not found at ${CHECKOUT_DIR}" >&2
	exit 2
fi

VSOCK_HEADER="${CHECKOUT_DIR}/Sources/CShim/include/vsock.h"
VSOCK_C="${CHECKOUT_DIR}/Sources/CShim/vsock.c"

if [ -f "${VSOCK_HEADER}" ] && [ -f "${VSOCK_C}" ]; then
	if ! grep -q '#elif defined(__linux__)' "${VSOCK_HEADER}"; then
		awk '
		/^#else$/ {
			getline line1
			getline line2
			getline line3
			if (line1 == "    #include <sys/socket.h>" &&
			    line2 == "    #include <linux/vm_sockets.h>" &&
			    line3 == "#endif /* __APPLE__ */") {
				print "#elif defined(__linux__)"
				print "    #include <sys/socket.h>"
				print "    #include <linux/vm_sockets.h>"
				print "#else"
				print "    #include <sys/socket.h>"
				print "#ifndef AF_VSOCK"
				print "#define AF_VSOCK 40"
				print "#endif"
				print "typedef struct sockaddr_vm {"
				print "    sa_family_t svm_family;"
				print "    unsigned short svm_reserved1;"
				print "    unsigned int svm_port;"
				print "    unsigned int svm_cid;"
				print "    unsigned char svm_zero[4];"
				print "} sockaddr_vm;"
				print "#endif /* __APPLE__ */"
			} else {
				print "#else"
				print line1
				print line2
				print line3
			}
			next
		}
		{ print }
		' "${VSOCK_HEADER}" > "${VSOCK_HEADER}.tmp"
		mv "${VSOCK_HEADER}.tmp" "${VSOCK_HEADER}"
	fi

	awk '
		/^const unsigned long VsockLocalCIDIoctl = IOCTL_VM_SOCKETS_GET_LOCAL_CID;$/ {
			print "#if defined(__FreeBSD__)"
			print "const unsigned long VsockLocalCIDIoctl = 0;"
			print "#else"
			print "const unsigned long VsockLocalCIDIoctl = IOCTL_VM_SOCKETS_GET_LOCAL_CID;"
			print "#endif"
			next
		}
		{ print }
	' "${VSOCK_C}" > "${VSOCK_C}.tmp"
	mv "${VSOCK_C}.tmp" "${VSOCK_C}"
fi

NIO_SSL_DIR="${ROOT_DIR}/.build/checkouts/swift-nio-ssl"
NIO_SSL_FILE="${NIO_SSL_DIR}/Sources/CNIOBoringSSL/ssl/ssl_lib.cc"

if [ -f "${NIO_SSL_FILE}" ] && ! grep -q 'CNIOBORINGSSL_FREEBSD_SYS_TIME' "${NIO_SSL_FILE}"; then
	awk '
		/^#include <CNIOBoringSSL_ssl.h>/ {
			print
			print "#if defined(__FreeBSD__)"
			print "#include <sys/time.h>"
			print "// CNIOBORINGSSL_FREEBSD_SYS_TIME"
			print "#endif"
			next
		}
		{ print }
	' "${NIO_SSL_FILE}" > "${NIO_SSL_FILE}.tmp"
	mv "${NIO_SSL_FILE}.tmp" "${NIO_SSL_FILE}"
fi
