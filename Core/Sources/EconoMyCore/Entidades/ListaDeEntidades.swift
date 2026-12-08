// Bancos y brókers que se pueden elegir como entidad de una cuenta.
//
// Fuente: Banco de España, «Listas de instituciones financieras monetarias: España»
// (lista-mfi-es.csv), descargada el 4 de diciembre de 2026: las 186 entidades de crédito
// con sede o sucursal en España. Se añaden cuatro marcas comerciales que no son una entidad
// aparte (imagin, Cajasur, Pibank y EVO Banco).
//
// Brókers: los más usados en España para invertir. Los que además son banco (MyInvestor,
// Renta 4, Revolut…) están en las dos listas.
//
// Es una lista pública y completa, así que la revisión de datos personales de
// scripts/compilar-en-publico.sh no mira este archivo.
//
// Formato de cada línea: clase|nombre que se ve|otros nombres para buscar (con ;)|h si es de
// los más habituales. La clase es «banco» o «broker».

extension Entidades {
    static let lineas = """
    banco|A&G Banco|A&G Banco, S.A.|
    banco|Abanca|Abanca Corporación Bancaria, S.A.;Novagalicia Banco|h
    banco|Allfunds|Allfunds Bank, S.A.|
    banco|Andbank|Andbank España Banca Privada, S.A.|
    banco|Aresbank|Aresbank, S.A.|
    banco|Arquia Banca|Arquia Bank, S.A.|
    banco|Attijariwafa Bank|Attijariwafa Bank Europe, Sucursal en España|
    banco|Avarda|Avarda Bank AB, Sucursal en España|
    banco|Banca March|Banca March, S.A.|
    banco|Banca Pueyo|Banca Pueyo, S.A.|
    banco|Banco Alcalá|Banco Alcalá, S.A.|
    banco|Banco BiG|Banco de Investimento Global, S.A., Sucursal en España|
    banco|Banco Cooperativo Español|Banco Cooperativo Español, S.A.|
    banco|Banco de Albacete|Banco de Albacete, S.A.|
    banco|Banco de Crédito Social Cooperativo|BCC|
    banco|Banco de Depósitos|Banco de Depósitos, S.A.|
    banco|Banco de la Nación Argentina|Banco de la Nación Argentina, Sucursal en España|
    banco|Banco Finantia|Banco Finantia, S.A., Sucursal en España|
    banco|Banco Mediolanum|Banco Mediolanum, S.A.|
    banco|Banco Occidental|Banco Occidental, S.A.|
    banco|Banco Pichincha|Banco Pichincha España, S.A.|
    banco|Banco Primus|Banco Primus, S.A., Sucursal en España|
    banco|Bank of Africa|Bank of Africa Europe, S.A.|
    banco|Bank of America|Bank of America Europe DAC, Sucursal en España|
    banco|Bank of Ireland|The Governor and Company of the Bank of Ireland, Sucursal en España|
    banco|Bankinter|Bankinter, S.A.|h
    banco|Banque Chaabi du Maroc|Banque Chaabi du Maroc, Sucursal en España|
    banco|Barclays|Barclays Bank Ireland PLC, Sucursal en España|
    banco|BBVA|Banco Bilbao Vizcaya Argentaria, S.A.|h
    banco|BFF Bank|BFF Bank, S.p.A., Sucursal en España|
    banco|BMW Bank|BMW Bank GmbH, Sucursal en España|
    banco|BNP Paribas|BNP Paribas S.A., Sucursal en España|
    banco|BNP Paribas Lease Group|BNP Paribas Lease Group S.A., Sucursal en España|
    banco|BNY|The Bank of New York Mellon SA/NV, Sucursal en España|
    banco|BPCE Lease|BPCE Lease, Sucursal en España|
    banco|BTG Pactual|BTG Pactual Europe SA, Sucursal en España|
    banco|bunq|Bunq B.V., Sucursal en España|
    banco|CA Auto Bank|CA Auto Bank, S.p.A., Sucursal en España|
    banco|CA Indosuez|CA Indosuez Wealth (Europe), Sucursal en España|
    banco|CACEIS Bank|CACEIS Bank Spain, S.A.|
    banco|Caixa Banco de Investimento|Caixa Banco de Investimento, S.A., Sucursal en España|
    banco|Caixa Ontinyent|Caja de Ahorros y Monte de Piedad de Ontinyent|
    banco|Caixa Popular|Caixa Popular-Caixa Rural, S. Coop. de Crédito V.|
    banco|Caixa Rural Altea|Caixa Rural Altea, Cooperativa de Crédito Valenciana|
    banco|Caixa Rural Benicarló|Caixa Rural Benicarló, S. Coop. de Crèdit V.|
    banco|Caixa Rural d'Algemesí|Caixa Rural d'Algemesí, S. Coop. V. de Crèdit|
    banco|Caixa Rural de Callosa d'en Sarrià|Caixa Rural de Callosa d'en Sarrià, Cooperativa de Crédito Valenciana|
    banco|Caixa Rural de l'Alcúdia|Caixa Rural de l'Alcúdia, Sociedad Cooperativa Valenciana de Crédito|
    banco|Caixa Rural de Turís|Caixa Rural de Turís, Cooperativa de Crédito Valenciana|
    banco|Caixa Rural Galega|Caixa Rural Galega, Sociedad Cooperativa de Crédito Limitada Gallega|
    banco|Caixa Rural La Vall San Isidro|Caixa Rural La Vall 'San Isidro', Sociedad Cooperativa de Crédito Valenciana|
    banco|Caixa Rural Les Coves de Vinromà|Caixa Rural Les Coves de Vinromà, S. Coop. de Crèdit V.|
    banco|Caixa Rural Sant Josep de Vilavella|Caixa Rural Sant Josep de Vilavella, S. Coop. de Crédito V.|
    banco|Caixa Rural Sant Vicent Ferrer de la Vall d'Uixó|Caixa Rural Sant Vicent Ferrer de la Vall d'Uixó, Coop. de Crèdit V.|
    banco|Caixa Rural Torrent|Caixa Rural Torrent, Cooperativa de Crèdit Valenciana|
    banco|Caixa Rural Vinaròs|Caixa Rural Vinaròs, S. Coop. de Crèdit V.|
    banco|CaixaBank|CaixaBank, S.A.;Bankia|h
    banco|Caja de Crédito de Petrel|Caja de Crédito de Petrel, Caja Rural, Cooperativa de Crédito Valenciana|
    banco|Caja de Ingenieros|Caixa de Crèdit dels Enginyers - Caja de Crédito de los Ingenieros, S. Coop. de Crédito|
    banco|Caja Rural Católico Agraria|Caja Rural Católico Agraria, S. Coop. de Crédito V.|
    banco|Caja Rural Central|Caja Rural Central, Sociedad Cooperativa de Crédito|
    banco|Caja Rural de Albal|Caja Rural de Albal, Coop. de Crédito V.|
    banco|Caja Rural de Alginet|Caja Rural de Alginet, Sociedad Cooperativa de Crédito Valenciana|
    banco|Caja Rural de Almendralejo|Caja Rural de Almendralejo, Sociedad Cooperativa de Crédito|
    banco|Caja Rural de Aragón|Caja Rural de Aragón, Sociedad Cooperativa de Crédito;Bantierra|
    banco|Caja Rural de Asturias|Caja Rural de Asturias, Sociedad Cooperativa de Crédito|
    banco|Caja Rural de Baena|Caja Rural de Baena Ntra. Sra. de Guadalupe, Sociedad Cooperativa de Crédito Andaluza|
    banco|Caja Rural de Cañete de las Torres|Caja Rural de Cañete de las Torres Ntra. Sra. del Campo, Sociedad Cooperativa Andaluza de Crédito|
    banco|Caja Rural de Casas Ibáñez|Caja Rural de Casas Ibáñez, S. Coop. de Crédito de Castilla-La Mancha|
    banco|Caja Rural de Cheste|Caja Rural de Cheste, Sociedad Cooperativa de Crédito Valenciana|
    banco|Caja Rural de Extremadura|Caja Rural de Extremadura, Sociedad Cooperativa de Crédito|
    banco|Caja Rural de Gijón|Caja Rural de Gijón, Sociedad Cooperativa Asturiana de Crédito|
    banco|Caja Rural de Granada|Caja Rural de Granada, Sociedad Cooperativa de Crédito|
    banco|Caja Rural de Guissona|Caja Rural de Guissona, Sociedad Cooperativa de Crédito|
    banco|Caja Rural de Jaén|Caja Rural de Jaén, Barcelona y Madrid, Sociedad Cooperativa de Crédito|
    banco|Caja Rural de Navarra|Caja Rural de Navarra, S. Coop. de Crédito|
    banco|Caja Rural de Nueva Carteya|Caja Rural de Nueva Carteya, Sociedad Cooperativa Andaluza de Crédito|
    banco|Caja Rural de Onda|Caja Rural Nuestra Señora de la Esperanza de Onda, S. Coop. de Crédito V.|
    banco|Caja Rural de Salamanca|Caja Rural de Salamanca, Sociedad Cooperativa de Crédito|
    banco|Caja Rural de Soria|Caja Rural de Soria, Sociedad Cooperativa de Crédito|
    banco|Caja Rural de Teruel|Caja Rural de Teruel, Sociedad Cooperativa de Crédito|
    banco|Caja Rural de Utrera|Caja Rural de Utrera, Sociedad Cooperativa Andaluza de Crédito|
    banco|Caja Rural de Villamalea|Caja Rural de Villamalea, S. Coop. de Crédito Agrario de Castilla-La Mancha|
    banco|Caja Rural de Villar|Caja Rural de Villar, Coop. de Crédito V.|
    banco|Caja Rural de Zamora|Caja Rural de Zamora, Cooperativa de Crédito|
    banco|Caja Rural del Sur|Caja Rural del Sur, S. Coop. de Crédito|
    banco|Caja Rural La Junquera de Chilches|Caja Rural La Junquera de Chilches, S. Coop. de Crédito V.|
    banco|Caja Rural Nuestra Madre del Sol|Caja Rural Nuestra Madre del Sol, S. Coop. Andaluza de Crédito|
    banco|Caja Rural Regional|Caja Rural Regional San Agustín Fuente Álamo Murcia, Sociedad Cooperativa de Crédito|
    banco|Caja Rural San Isidro de Vilafamés|Caja Rural San Isidro de Vilafamés, S. Coop. de Crédito V.|
    banco|Caja Rural San Jaime de Alquerías|Caja Rural San Jaime de Alquerías Niño Perdido, S. Coop. de Crédito V.|
    banco|Caja Rural San José de Alcora|Caja Rural San José de Alcora, S. Coop. de Crédito V.|
    banco|Caja Rural San José de Almassora|Caja Rural San José de Almassora, S. Coop. de Crédito V.|
    banco|Caja Rural San José de Burriana|Caja Rural San José de Burriana, S. Coop. de Crédito V.|
    banco|Caja Rural San José de Nules|Caja Rural San José de Nules, S. Coop. de Crédito V.|
    banco|Caja Rural San Roque de Almenara|Caja Rural San Roque de Almenara, S. Coop. de Crédito V.|
    banco|Cajamar|Cajamar Caja Rural, Sociedad Cooperativa de Crédito|h
    banco|Cajasiete|Cajasiete, Caja Rural, Sociedad Cooperativa de Crédito|
    banco|Cajasur|Kutxabank|
    banco|CajaViva Caja Rural|Caja Rural de Burgos, Fuentepelayo, Segovia y Castelldans, Sociedad Cooperativa de Crédito|
    banco|CBNK|CBNK Banco de Colectivos, S.A.;Banco Caminos;Bancofar|
    banco|Cecabank|Cecabank, S.A.|
    banco|Cetelem|Banco Cetelem, S.A.|
    banco|China Construction Bank|China Construction Bank (Europe), S.A., Sucursal en España|
    banco|Citibank|Citibank Europe Plc, Sucursal en España|
    banco|Claas Financial Services|Claas Financial Services, S.A.S., Sucursal en España|
    banco|CNH Industrial Capital|CNH Industrial Capital Europe, S.A.S., Sucursal en España|
    banco|Cofidis|Cofidis, S.A., Sucursal en España|
    banco|Colonya Caixa Pollença|Colonya - Caixa d'Estalvis de Pollença|
    banco|Commerzbank|Commerzbank Aktiengesellschaft, Sucursal en España|
    banco|Crédit Agricole CIB|Crédit Agricole Corporate and Investment Bank, Sucursal en España|
    banco|Crédit Agricole Leasing & Factoring|Crédit Agricole Leasing & Factoring, Sucursal en España|
    banco|Crédit Agricole Sud Méditerranée|Caisse Régionale de Crédit Agricole Mutuel Sud-Méditerranée|
    banco|Crédit Mutuel Leasing|Crédit Mutuel Leasing, Sucursal en España|
    banco|De Lage Landen|De Lage Landen International B.V., Sucursal en España;DLL|
    banco|Dell Bank|Dell Bank International DAC, Sucursal en España|
    banco|Deutsche Bank|Deutsche Bank, Sociedad Anónima Española|
    banco|Deutsche Bank AG|Deutsche Bank, A.G., Sucursal en España|
    banco|Deutsche Pfandbriefbank|Deutsche Pfandbriefbank AG, Sucursal en España|
    banco|EBN Banco|EBN Banco de Negocios, S.A.|
    banco|Edmond de Rothschild|Edmond de Rothschild (Europe), Sucursal en España|
    banco|Eurocaja Rural|Eurocaja Rural, Sociedad Cooperativa de Crédito|
    banco|EVO Banco|Bankinter|
    banco|FCE Bank|FCE Bank Plc, Sucursal en España;Ford Credit|
    banco|Fiare Banca Ética|Banca Popolare Etica, Sucursal en España|
    banco|Genefim|Genefim, Sucursal en España|
    banco|Globalcaja|Caja Rural de Albacete, Ciudad Real y Cuenca, Sociedad Cooperativa de Crédito|
    banco|Goldman Sachs|Goldman Sachs Bank Europe SE, Sucursal en España|
    banco|Haitong Bank|Haitong Bank, S.A., Sucursal en España|
    banco|Honda Bank|Honda Bank GmbH, Sucursal en España|
    banco|HSBC|HSBC Continental Europe, Sucursal en España|
    banco|Ibercaja|Ibercaja Banco, S.A.|h
    banco|IC Financial Services|IC Financial Services, Sucursal en España|
    banco|ICBC|Industrial and Commercial Bank of China (Europe) S.A., Sucursal en España|
    banco|ICO|Instituto de Crédito Oficial|
    banco|imagin|CaixaBank|
    banco|ING|ING Bank, N.V., Sucursal en España|h
    banco|Intesa Sanpaolo|Intesa Sanpaolo S.p.A., Sucursal en España|
    banco|Inversis|Banco Inversis, S.A.|
    banco|J. Safra Sarasin|Banque J. Safra Sarasin (Luxembourg) SA, Sucursal en España|
    banco|J.P. Morgan|J.P. Morgan SE, Sucursal en España|
    banco|JCB Finance|J.C.B. Finance S.A.S., Sucursal en España|
    banco|John Deere Bank|John Deere Bank, S.A., Sucursal en España|
    banco|Julius Baer|Bank Julius Baer Europe, S.A., Sucursal en España|
    banco|Kutxabank|Kutxabank, S.A.|h
    banco|Laboral Kutxa|Caja Laboral Popular, Coop. de Crédito|
    banco|Lombard Odier|Lombard Odier (Europe), S.A., Sucursal en España|
    banco|Mediobanca|Mediobanca, Sucursal en España|
    banco|MicroBank|Nuevo Micro Bank, S.A.|
    banco|Mirabaud|Mirabaud & Cie (Europe) S.A., Sucursal en España|
    banco|Miralta Finance Bank|Miralta Finance Bank, S.A.|
    banco|Mizuho|Mizuho Bank Europe N.V., Sucursal en España|
    banco|Monzo|Monzo Bank Europe DAC, Sucursal en España|
    banco|MoraBanc|MoraBanc, S.A.|
    banco|Morgan Stanley|Morgan Stanley Europe SE, Sucursal en España|
    banco|MUFG|MUFG Bank (Europe) N.V., Sucursal en España|
    banco|MyInvestor|MyInvestor Banco, S.A.|
    banco|N26|N26 Bank SE, Sucursal en España|
    banco|Natixis|Natixis, S.A., Sucursal en España|
    banco|Oddo BHF|Oddo BHF SCA, Sucursal en España|
    banco|Openbank|Openbank, S.A.|h
    banco|Pibank|Banco Pichincha España|
    banco|Pictet|Bank Pictet & Cie (Europe) AG, Sucursal en España|
    banco|Qonto|Qonto S.A., Sucursal en España|
    banco|Rabobank|Coöperatieve Rabobank U.A., Sucursal en España|
    banco|RCI Banque|RCI Banque, S.A., Sucursal en España;Mobilize Financial Services|
    banco|Renta 4 Banco|Renta 4 Banco, S.A.|
    banco|Revolut|Revolut Bank UAB, Sucursal en España|h
    banco|Riverbank|Riverbank SA, Sucursal en España|
    banco|Ruralnostra|Ruralnostra, Sociedad Cooperativa de Crédito Valenciana|
    banco|Sabadell|Banco de Sabadell, S.A.;Banco Sabadell|h
    banco|Sabadell Consumer Finance|Sabadell Consumer Finance, S.A.|
    banco|Santander|Banco Santander, S.A.;Banco Popular|h
    banco|Santander Investment|Santander Investment, S.A.|
    banco|Singular Bank|Singular Bank, S.A.;Self Bank|
    banco|SMBC|SMBC Bank EU AG, Sucursal en España|
    banco|Société Générale|Société Générale, Sucursal en España|
    banco|Solaris|Solaris SE, Sucursal en España|
    banco|Toyota Kreditbank|Toyota Kreditbank GmbH, Sucursal en España|
    banco|Trade Republic|Trade Republic Bank GmbH, Sucursal en España|
    banco|Triodos Bank|Triodos Bank, N.V., Sucursal en España|
    banco|UBS|UBS Europe SE, Sucursal en España|
    banco|Unicaja|Unicaja Banco, S.A.;Liberbank;EspañaDuero|h
    banco|UniCredit|UniCredit, S.p.A., Sucursal en España|
    banco|UniCredit Bank GmbH|UniCredit Bank GmbH, Sucursal en España|
    banco|UniCredit NV/SA|UniCredit NV/SA, Sucursal en España|
    banco|Volkswagen Bank|Volkswagen Bank GmbH, Sucursal en España|
    banco|Western Union|Western Union International Bank GmbH, Sucursal en España|
    banco|WiZink|WiZink Bank, S.A.|
    banco|Younited|Younited, Sucursal en España|
    broker|DEGIRO|flatexDEGIRO Bank AG|
    broker|eToro|eToro (Europe) Ltd|
    broker|Freedom24|Freedom Finance Europe Ltd|
    broker|Interactive Brokers|Interactive Brokers Ireland Limited|
    broker|Lightyear|Lightyear Europe AS|
    broker|MyInvestor|MyInvestor Banco, S.A.|
    broker|Renta 4 Banco|Renta 4 Banco, S.A.|
    broker|Revolut|Revolut Bank UAB|
    broker|Scalable Capital||
    broker|Trade Republic|Trade Republic Bank GmbH|
    broker|XTB|XTB S.A.|
    """
}
