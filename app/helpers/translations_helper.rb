module TranslationsHelper
  TRANSLATIONS = {
    api_tokens: { "🇺🇸": "Read-only API tokens for scripts and agents", "🇪🇸": "Tokens de API de solo lectura para scripts y agentes", "🇫🇷": "Jetons d'API en lecture seule pour scripts et agents", "🇮🇳": "स्क्रिप्ट और एजेंट के लिए केवल-पढ़ने वाले API टोकन", "🇩🇪": "Schreibgeschützte API-Tokens für Skripte und Agenten", "🇧🇷": "Tokens de API somente leitura para scripts e agentes" },
    book_author: { "🇺🇸": "Author", "🇪🇸": "Autor", "🇫🇷": "Auteur", "🇮🇳": "लेखक", "🇩🇪": "Autor", "🇧🇷": "Autor" },
    book_subtitle: { "🇺🇸": "Subtitle", "🇪🇸": "Subtítulo", "🇫🇷": "Sous-titre", "🇮🇳": "उपशीर्षक", "🇩🇪": "Untertitel", "🇧🇷": "Subtítulo" },
    book_title: { "🇺🇸": "Book title", "🇪🇸": "Título del libro", "🇫🇷": "Titre du livre", "🇮🇳": "पुस्तक का शीर्षक", "🇩🇪": "Buchtitel", "🇧🇷": "Título do livro" },
    connect_app: { "🇺🇸": "An app wants to act as you in Writebook. Choose whether it can only read books, or also change them.", "🇪🇸": "Una app quiere actuar como tú en Writebook. Elige si solo puede leer libros o también cambiarlos.", "🇫🇷": "Une application veut agir en votre nom dans Writebook. Choisissez si elle peut seulement lire les livres ou aussi les modifier.", "🇮🇳": "एक ऐप Writebook में आपकी ओर से काम करना चाहता है। चुनें कि वह केवल किताबें पढ़ सकता है या उन्हें बदल भी सकता है।", "🇩🇪": "Eine App möchte in Writebook in Ihrem Namen handeln. Wählen Sie, ob sie Bücher nur lesen oder auch ändern darf.", "🇧🇷": "Um app quer agir como você no Writebook. Escolha se ele pode apenas ler livros ou também alterá-los." },
    connect_device: { "🇺🇸": "Check that your terminal shows this code. The device will get full access to Writebook as you.", "🇪🇸": "Comprueba que tu terminal muestra este código. El dispositivo tendrá acceso completo a Writebook como tú.", "🇫🇷": "Vérifiez que votre terminal affiche ce code. L'appareil aura un accès complet à Writebook en votre nom.", "🇮🇳": "जाँचें कि आपका टर्मिनल यही कोड दिखा रहा है। डिवाइस को आपकी ओर से Writebook तक पूरी पहुँच मिलेगी।", "🇩🇪": "Prüfen Sie, ob Ihr Terminal diesen Code zeigt. Das Gerät erhält in Ihrem Namen vollen Zugriff auf Writebook.", "🇧🇷": "Confira se o seu terminal mostra este código. O dispositivo terá acesso total ao Writebook como você." },
    connect_device_read_only: { "🇺🇸": "Check that your terminal shows this code. The device will be able to read, but not change, your books.", "🇪🇸": "Comprueba que tu terminal muestra este código. El dispositivo podrá leer tus libros, pero no cambiarlos.", "🇫🇷": "Vérifiez que votre terminal affiche ce code. L'appareil pourra lire vos livres, mais pas les modifier.", "🇮🇳": "जाँचें कि आपका टर्मिनल यही कोड दिखा रहा है। डिवाइस आपकी किताबें पढ़ सकेगा, पर बदल नहीं सकेगा।", "🇩🇪": "Prüfen Sie, ob Ihr Terminal diesen Code zeigt. Das Gerät kann Ihre Bücher lesen, aber nicht ändern.", "🇧🇷": "Confira se o seu terminal mostra este código. O dispositivo poderá ler seus livros, mas não alterá-los." },
    connected_apps: { "🇺🇸": "Apps you connected, such as AI assistants", "🇪🇸": "Apps que conectaste, como asistentes de IA", "🇫🇷": "Applications que vous avez connectées, comme des assistants IA", "🇮🇳": "आपके जोड़े गए ऐप, जैसे AI सहायक", "🇩🇪": "Apps, die Sie verbunden haben, z. B. KI-Assistenten", "🇧🇷": "Apps que você conectou, como assistentes de IA" },
    connected_outside_apps: { "🇺🇸": "Apps people on this account connected, such as AI assistants", "🇪🇸": "Apps que conectaron las personas de esta cuenta, como asistentes de IA", "🇫🇷": "Applications connectées par les personnes de ce compte, comme des assistants IA", "🇮🇳": "इस खाते के लोगों द्वारा जोड़े गए ऐप, जैसे AI सहायक", "🇩🇪": "Apps, die Personen in diesem Konto verbunden haben, z. B. KI-Assistenten", "🇧🇷": "Apps que as pessoas desta conta conectaram, como assistentes de IA" },
    custom_styles: { "🇺🇸": "Add custom CSS styles. Use Caution: you could break things.", "🇪🇸": "Agrega estilos CSS personalizados. Usa precaución: podrías romper cosas.", "🇫🇷": "Ajoutez des styles CSS personnalisés. Utilisez avec précaution : vous pourriez casser des choses.", "🇮🇳": "कस्टम CSS स्टाइल जोड़ें। सावधानी बरतें: आप चीज़ों को तोड़ सकते हैं।", "🇩🇪": "Fügen Sie benutzerdefinierte CSS-Stile hinzu. Vorsicht: Sie könnten Dinge kaputt machen.", "🇧🇷": "Adicione estilos CSS personalizados. Use com cuidado: você pode quebrar coisas." },
    email_address:  { "🇺🇸": "Enter your email address", "🇪🇸": "Introduce tu correo electrónico", "🇫🇷": "Entrez votre adresse courriel", "🇮🇳": "अपना ईमेल पता दर्ज करें", "🇩🇪": "Geben Sie Ihre E-Mail-Adresse ein", "🇧🇷": "Insira seu endereço de email" },
    outside_apps: { "🇺🇸": "Choose which outside apps, such as AI assistants, people can connect: any app, only verified apps, or none.", "🇪🇸": "Elige qué apps externas, como asistentes de IA, puede conectar la gente: cualquiera, solo las verificadas o ninguna.", "🇫🇷": "Choisissez quelles applications externes, comme des assistants IA, les personnes peuvent connecter : toutes, seulement les vérifiées, ou aucune.", "🇮🇳": "चुनें कि लोग कौन-से बाहरी ऐप, जैसे AI सहायक, जोड़ सकते हैं: कोई भी, केवल सत्यापित, या कोई नहीं।", "🇩🇪": "Wählen Sie, welche externen Apps, z. B. KI-Assistenten, verbunden werden dürfen: alle, nur verifizierte oder keine.", "🇧🇷": "Escolha quais apps externos, como assistentes de IA, as pessoas podem conectar: qualquer um, só os verificados ou nenhum." },
    password: { "🇺🇸": "Enter your password", "🇪🇸": "Introduce tu contraseña", "🇫🇷": "Saisissez votre mot de passe", "🇮🇳": "अपना पासवर्ड दर्ज करें", "🇩🇪": "Geben Sie Ihr Passwort ein", "🇧🇷": "Insira sua senha" },
    picture_caption: { "🇺🇸": "Picture caption", "🇪🇸": "Subtítulo de la imagen", "🇫🇷": "Légende de l'image", "🇮🇳": "चित्र का कैप्शन", "🇩🇪": "Bildunterschrift", "🇧🇷": "Legenda da imagem" },
    transfer_session: { "🇺🇸": "Share to get them back into their account", "🇪🇸": "Comparte para que vuelvan a acceder a su cuenta", "🇫🇷": "Partagez pour les reconnecter à leur compte", "🇮🇳": "उन्हें उनके खाते में वापस लाने के लिए साझा करें", "🇩🇪": "Teilen, um ihnen den Zugang zu ihrem Konto zu ermöglichen", "🇧🇷": "Compartilhe para que eles voltem a acessar sua conta" },
    transfer_session_self: { "🇺🇸": "Link to automatically log in on another device", "🇪🇸": "Enlace para iniciar sesión automáticamente en otro dispositivo", "🇫🇷": "Lien pour se connecter automatiquement sur un autre appareil", "🇮🇳": "किसी अन्य डिवाइस पर स्वचालित रूप से लॉग इन करने के लिए लिंक", "🇩🇪": "Link, um sich automatisch auf einem anderen Gerät anzumelden", "🇧🇷": "Link para fazer login automaticamente em outro dispositivo" },
    update_password: { "🇺🇸": "Change password", "🇪🇸": "Cambiar contraseña", "🇫🇷": "Changer le mot de passe", "🇮🇳": "पासवर्ड बदलें", "🇩🇪": "Passwort ändern", "🇧🇷": "Alterar senha" },
    user_name: { "🇺🇸": "Enter your name", "🇪🇸": "Introduce tu nombre", "🇫🇷": "Entrez votre nom", "🇮🇳": "अपना नाम दर्ज करें", "🇩🇪": "Geben Sie Ihren Namen ein", "🇧🇷": "Insira seu nome" }
  }

  def translations_for(translation_key)
    tag.dl(class: "language-list") do
      TRANSLATIONS[translation_key].map do |language, translation|
        concat tag.dt(language)
        concat tag.dd(translation, class: "margin-none")
      end
    end
  end

  def translation_button(translation_key)
    tag.div(class: "position-relative", data: { controller: "popover", action: "keydown.esc->popover#close click@document->popover#closeOnClickOutside", popover_orientation_top_class: "popover-orientation-top" }) do
      tag.button(type: "button", class: "btn", tabindex: -1, data: { action: "popover#toggle" }) do
        concat image_tag("globe.svg", size: 20, role: "presentation", class: "color-icon")
        concat tag.span("Translate", class: "for-screen-reader")
      end +
      tag.dialog(class: "lanuage-list-menu popover shadow", data: { popover_target: "menu" }) do
        translations_for(translation_key)
      end
    end
  end
end
