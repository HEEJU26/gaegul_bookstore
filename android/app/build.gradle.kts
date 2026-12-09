import java.util.Base64
import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.tasks.KotlinCompile

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // Kotlin Gradle Plugin은 여기서 적용하지 않는다. Flutter Gradle Plugin이
    // 대신 적용한다(직접 적용하면 "applies the Kotlin Gradle Plugin" 경고, 15단계)
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 출시 서명(15단계). 업로드 키 정보는 android/key.properties(gitignore)에만 있다.
// 경로에 한글이 있어 UTF-8로 읽는다
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.reader(Charsets.UTF_8).use { load(it) }
}
val hasUploadKey = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
    .all { !keyProperties.getProperty(it).isNullOrBlank() }
// -P testSigning=true(flutter build apk -P testSigning=true)면 이 PC 디버그 키로
// 서명한다(0.2.0+4까지의 테스트 APK와 같은 키)
val testSigning = (project.findProperty("testSigning") as String?) == "true"

// 실행 값(--dart-define, --dart-define-from-file)을 읽는다. Flutter가 "키=값"을
// base64로 바꿔 쉼표로 이어 `dart-defines` 속성에 넘긴다
val dartDefines: Map<String, String> = (project.findProperty("dart-defines") as String?)
    ?.split(",")
    ?.mapNotNull { runCatching { String(Base64.getDecoder().decode(it)) }.getOrNull() }
    ?.mapNotNull { entry -> entry.split("=", limit = 2).takeIf { it.size == 2 }?.let { it[0] to it[1] } }
    ?.toMap() ?: emptyMap()

android {
    namespace = "kr.westone.gaegulbook"
    // 15단계: Flutter 기본값(36)이지만 출시 기준으로 적어 둔다
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "kr.westone.gaegulbook"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // 카카오 로그인 리다이렉트 스킴(kakao{네이티브 앱 키}). 키는 config/dev.json
        // (gitignore)에만 두고 저장소에 넣지 않는다. 없으면 로그인만 실패한다
        manifestPlaceholders["kakaoNativeAppKey"] = dartDefines["KAKAO_NATIVE_APP_KEY"] ?: "unset"
    }

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // 업로드 키(key.properties)로 서명한다. -P testSigning=true면 디버그 키.
            // 둘 다 아니면 아래 검사가 릴리스 빌드를 멈춘다
            signingConfig = when {
                testSigning -> signingConfigs.getByName("debug")
                hasUploadKey -> signingConfigs.getByName("upload")
                else -> null
            }
            // 코드 축소(R8)에서 지키는 규칙(카카오 SDK 플러그인)
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

// Kotlin은 Java와 같은 17로 컴파일한다(예전 kotlinOptions. 플러그인을 Flutter가
// 적용하므로 kotlin { } 대신 컴파일 작업에 직접 준다)
tasks.withType<KotlinCompile>().configureEach {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

// 릴리스 빌드인데 서명 키가 없으면 서명 안 된 파일을 만들지 않고 멈춘다
gradle.taskGraph.whenReady {
    val releaseTask = allTasks.any { it.project == project && it.name.contains("Release") }
    if (releaseTask && !testSigning && !hasUploadKey) {
        throw GradleException(
            "출시 서명 키가 없다: android/key.properties(storeFile·storePassword·keyAlias·" +
                "keyPassword)를 두거나, 테스트 APK면 -P testSigning=true로 디버그 키를 쓴다"
        )
    }
}

flutter {
    source = "../.."
}
