/// Lo que la app dice de dónde están los datos. Están juntos para que digan todos lo mismo y
/// para que las pruebas los vigilen: antes la bienvenida decía «Tus datos no salen de este
/// iPhone», y no era verdad, porque van en la copia de seguridad de iCloud del iPhone.
enum TextosDePrivacidad {
    /// La ventaja «Privada» de la bienvenida.
    static let bienvenida =
        "Tus datos se guardan en este iPhone y en su copia de seguridad de iCloud, si la tienes activada. "
        + "La app no tiene servidores."

    /// El consejo del último paso de la bienvenida.
    static let consejoDeCopia =
        "Haz una copia de seguridad cada semana desde Ajustes. "
        + "Si no tienes activada la copia de iCloud del iPhone, es la única forma de no perder tus datos."

    /// Bajo el aviso de Ajustes cuando la última copia es vieja o no hay ninguna.
    static let avisoDeCopia = "Si no tienes la copia de iCloud del iPhone, es lo que te protege si lo pierdes."

    /// Bajo «Precios automáticos», en Ajustes: lo que se envía de verdad. Antes decía «con su
    /// ISIN. Solo envía eso», y de una cripto sin ISIN se envía el nombre que le pusiste.
    static let preciosAutomaticos = """
        Al abrir la app, como mucho cada 15 minutos, EconoMy pide a Yahoo Finance el precio de tus activos. \
        Le envía el ISIN de cada uno o, en una cripto sin ISIN, el nombre que le pusiste; después, el símbolo \
        con el que cotiza. Como en cualquier consulta por internet, Yahoo ve tu dirección IP. \
        Nunca se envía cuántas participaciones tienes ni ningún importe, y las consultas van sin cookies. \
        Los ETF y las acciones llegan con unos minutos de retraso; los fondos, con su último valor liquidativo.
        """

    /// Para qué sirve la copia de la app, en su pantalla.
    static let paraQueSirveLaCopia =
        "Te sirve si borras la app, o si cambias de iPhone y no tienes su copia de iCloud."
}
