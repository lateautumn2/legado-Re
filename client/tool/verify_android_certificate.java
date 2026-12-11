import com.android.apksig.ApkVerifier;
import java.io.File;
import java.security.MessageDigest;
import java.util.HexFormat;

class VerifyAndroidCertificate {
    public static void main(String[] args) throws Exception {
        if (args.length != 2 || !args[1].matches("[0-9a-f]{64}")) {
            throw new IllegalArgumentException("Usage: verify_android_certificate.java <apk> <sha256>");
        }
        var result = new ApkVerifier.Builder(new File(args[0])).build().verify();
        if (!result.isVerified()) {
            throw new IllegalStateException("APK signature did not verify: " + result.getAllErrors());
        }
        var signers = result.getSignerCertificates();
        if (signers.size() != 1) {
            throw new IllegalStateException("Expected exactly one APK signing certificate, found " + signers.size());
        }
        var hash = MessageDigest.getInstance("SHA-256").digest(signers.get(0).getEncoded());
        var actual = HexFormat.of().formatHex(hash);
        if (!actual.equals(args[1])) {
            throw new IllegalStateException("APK certificate SHA-256 " + actual + " does not match the release fingerprint.");
        }
        System.out.println("Verified APK with the configured Reading Re release certificate.");
    }
}
