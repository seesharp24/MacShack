// Build with shims/Security/ShackKeychain.m renamed as in CONTRIBUTING.md.
// Compare an in-memory public certificate to the native macOS result. No keychain writes.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <assert.h>
#include <dlfcn.h>

extern int32_t ShackCopyOwner(void *item, void **owner);

int main(int argc, char **argv) {
    @autoreleasepool {
        assert(argc == 2 || argc == 3);
        NSData *der = [NSData dataWithContentsOfFile:@(argv[1])];
        assert(der);
        SecCertificateRef cert = SecCertificateCreateWithData(NULL, (__bridge CFDataRef)der);
        assert(cert);
        SecKeychainRef native = NULL;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        OSStatus expected = SecKeychainItemCopyKeychain((SecKeychainItemRef)cert, &native);
#pragma clang diagnostic pop
        assert(expected == errSecNoSuchKeychain && !native);
        void *owner = (void *)1;
        assert(ShackCopyOwner((void *)cert, &owner) == expected && !owner);
        owner = (void *)1;
        assert(ShackCopyOwner(NULL, &owner) == errSecParam && !owner);
        assert(ShackCopyOwner((void *)cert, NULL) == errSecParam);
        if (argc == 3) {
            // Exercise the local .NET wrapper against macOS with the same certificate.
            void *lib = dlopen(argv[2], RTLD_LOCAL | RTLD_NOW);
            if (!lib) { fprintf(stderr, "%s\n", dlerror()); return 1; }
            int32_t (*copyOwner)(SecKeychainItemRef, SecKeychainRef *) =
                dlsym(lib, "AppleCryptoNative_SecKeychainItemCopyKeychain");
            assert(copyOwner && copyOwner((SecKeychainItemRef)cert, &native) == 0 && !native);
            dlclose(lib);
            puts(".NET temporary certificate ok");
        }
        CFRelease(cert);
        puts("keychain owner ok");
    }
}
