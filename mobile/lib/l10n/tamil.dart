// Tamil words for the app, keyed by the English text shown in the code.
//
// Written by the developer, not yet checked by a native speaker in a shop.
// Shop words people already say in English (bill, UPI, GST, QR, Bluetooth)
// are kept in English letters or written as said, because that is how
// they are used at the counter. Keep `{name}` parts exactly as they are:
// the app fills them in.
//
// To change a word, change only the text on the right. A phrase missing
// here shows in English.

/// Tamil text for each English phrase in the app.
const tamilStrings = <String, String>{
  // Sign in and errors from the server
  'No connection to the billing server. Check your internet and try again.': 'பில்லிங் சர்வருடன் இணைப்பு இல்லை. இணையத்தைச் சரிபார்த்து மீண்டும் முயலுங்கள்.',
  'Please sign in again.': 'மீண்டும் உள்நுழையுங்கள்.',
  'Something went wrong ({code}).': 'ஏதோ தவறு நடந்தது ({code}).',
  'Could not download the file. Check your internet and try again.': 'கோப்பைப் பதிவிறக்க முடியவில்லை. இணையத்தைச் சரிபார்த்து மீண்டும் முயலுங்கள்.',
  'Could not download the file ({code}).':
      'கோப்பைப் பதிவிறக்க முடியவில்லை ({code}).',
  'Sign in did not return a session. Please try again.':
      'உள்நுழைவு முடியவில்லை. மீண்டும் முயலுங்கள்.',
  'Enter your email and password.':
      'உங்கள் மின்னஞ்சலையும் கடவுச்சொல்லையும் உள்ளிடுங்கள்.',
  'Welcome to AI Billing': 'AI Billing-க்கு வரவேற்கிறோம்',
  'Sign in with the same account you use on the web.':
      'இணையத்தில் பயன்படுத்தும் அதே கணக்கில் உள்நுழையுங்கள்.',
  'Email': 'மின்னஞ்சல்',
  'Password': 'கடவுச்சொல்',
  'Show password': 'கடவுச்சொல்லைக் காட்டு',
  'Hide password': 'கடவுச்சொல்லை மறை',
  'Server address': 'சர்வர் முகவரி',
  'Sign in': 'உள்நுழை',
  'Hide server address': 'சர்வர் முகவரியை மறை',
  'Use a different server': 'வேறு சர்வரைப் பயன்படுத்து',
  'Choose your shop': 'உங்கள் கடையைத் தேர்ந்தெடுங்கள்',
  'This account has no shop yet. Create one on the web app first.': 'இந்தக் கணக்கில் இன்னும் கடை இல்லை. முதலில் வெப் ஆப்பில் ஒன்றை உருவாக்குங்கள்.',
  'My shop': 'என் கடை',

  // Dates and greetings
  'Good morning': 'காலை வணக்கம்',
  'Good afternoon': 'மதிய வணக்கம்',
  'Good evening': 'மாலை வணக்கம்',
  'at {time}': '{time} மணிக்கு',
  'on {date}, {time}': '{date}, {time}',
  'earlier': 'முன்பு',

  // Bottom bar and home
  'Home': 'முகப்பு',
  'Bills': 'பில்கள்',
  'Customers': 'வாடிக்கையாளர்கள்',
  'More': 'மேலும்',
  'New bill': 'புதிய பில்',
  'Your shop': 'உங்கள் கடை',
  'Refresh': 'புதுப்பி',
  'Drafts': 'வரைவுகள்',
  'Recent bills': 'சமீபத்திய பில்கள்',
  'See all': 'எல்லாம் பார்',
  'No bills yet. Tap New bill to make your first one.':
      'இன்னும் பில் இல்லை. முதல் பில்லுக்கு புதிய பில்-ஐத் தட்டுங்கள்.',
  '{n} sale on this phone': 'இந்த போனில் {n} விற்பனை',
  '{n} sales on this phone': 'இந்த போனில் {n} விற்பனைகள்',
  'One needs a look before it can be sent':
      'அனுப்பும் முன் ஒன்றைச் சரிபார்க்க வேண்டும்',
  '{amount} waiting for internet': '{amount} இணையத்துக்காகக் காத்திருக்கிறது',
  'Sending…': 'அனுப்புகிறது…',
  'Send now': 'இப்போது அனுப்பு',
  "Today's sales": 'இன்றைய விற்பனை',
  '{n} bill today': 'இன்று {n} பில்',
  '{n} bills today': 'இன்று {n} பில்கள்',
  'Collected this month: {amount}': 'இந்த மாதம் வசூல்: {amount}',
  '{amount} to collect': 'வசூலிக்க வேண்டியது {amount}',
  '{n} bill is overdue': '{n} பில் தவணை தாண்டியது',
  '{n} bills are overdue': '{n} பில்கள் தவணை தாண்டியவை',
  'Nothing overdue': 'தவணை தாண்டியது எதுவும் இல்லை',

  // Bills
  'All': 'அனைத்தும்',
  'Unpaid': 'செலுத்தவில்லை',
  'Part paid': 'பகுதி செலுத்தியது',
  'Overdue': 'தவணை தாண்டியது',
  'Paid': 'செலுத்தியது',
  'Draft': 'வரைவு',
  'Cancelled': 'ரத்து',
  'Search bill number, customer or phone':
      'பில் எண், வாடிக்கையாளர் அல்லது போன் எண்ணைத் தேடுங்கள்',
  'No bills here.': 'இங்கே பில் இல்லை.',
  'Bill': 'பில்',
  'Draft bill': 'வரைவு பில்',
  'Walk-in': 'நேரடி',
  'Walk-in Customer': 'நேரடி வாடிக்கையாளர்',
  'Walk-in customer': 'நேரடி வாடிக்கையாளர்',
  'Issued {date}': '{date} அன்று வழங்கியது',
  'due {date}': '{date} க்குள் செலுத்த வேண்டும்',
  '{paid} paid, {due} still due': '{paid} செலுத்தியது, இன்னும் {due} பாக்கி',
  'Items': 'பொருட்கள்',
  'Item': 'பொருள்',
  'GST': 'GST',
  'Subtotal': 'கூட்டுத்தொகை',
  'Discount': 'தள்ளுபடி',
  'Round off': 'முழுமையாக்கல்',
  'Total': 'மொத்தம்',
  'Payments': 'கட்டணங்கள்',
  'Share': 'பகிர்',
  'Print': 'அச்சிடு',
  'Mark sent': 'அனுப்பியதாகக் குறி',
  'Record payment': 'கட்டணத்தைப் பதிவு செய்',
  'Bill marked as sent': 'பில் அனுப்பியதாகக் குறிக்கப்பட்டது',
  'Sent to {printer}': '{printer}-க்கு அனுப்பப்பட்டது',
  'Could not open sharing on this phone.':
      'இந்த போனில் பகிர்வைத் திறக்க முடியவில்லை.',
  'Payment saved': 'கட்டணம் சேமிக்கப்பட்டது',

  // After a sale
  'Sale saved on phone': 'விற்பனை போனில் சேமிக்கப்பட்டது',
  'Sale complete': 'விற்பனை முடிந்தது',
  'Saved to pay later': 'பின்னர் செலுத்த சேமிக்கப்பட்டது',
  'Bill number pending': 'பில் எண் இன்னும் வரவில்லை',
  'It will be sent by itself when the internet is back, and gets its bill number then.':
      'இணையம் வந்ததும் தானாக அனுப்பப்படும், அப்போது பில் எண் கிடைக்கும்.',
  'Print receipt': 'ரசீதை அச்சிடு',
  'View bill': 'பில்லைப் பார்',
  'Next bill': 'அடுத்த பில்',
  'Done': 'முடிந்தது',

  // Customers
  'Choose customer': 'வாடிக்கையாளரைத் தேர்ந்தெடுங்கள்',
  'Name or phone number': 'பெயர் அல்லது போன் எண்',
  'Add new customer': 'புதிய வாடிக்கையாளரைச் சேர்',
  'No customer found.': 'வாடிக்கையாளர் கிடைக்கவில்லை.',
  '{amount} due': '{amount} பாக்கி',
  'Enter the customer name.': 'வாடிக்கையாளர் பெயரை உள்ளிடுங்கள்.',
  'New customer': 'புதிய வாடிக்கையாளர்',
  'Name': 'பெயர்',
  'Mobile number (optional)': 'மொபைல் எண் (விருப்பம்)',
  'Save customer': 'வாடிக்கையாளரைச் சேமி',
  '{item} added': '{item} சேர்க்கப்பட்டது',
  'Add': 'சேர்',
  'To collect from customers': 'வாடிக்கையாளர்களிடம் வசூலிக்க வேண்டியது',
  'Search name or phone': 'பெயர் அல்லது போன் எண்ணைத் தேடுங்கள்',
  'No customers yet.': 'இன்னும் வாடிக்கையாளர்கள் இல்லை.',
  'Settled': 'தீர்ந்தது',
  'Could not open WhatsApp.': 'WhatsApp-ஐத் திறக்க முடியவில்லை.',
  'Could not start a call.': 'அழைப்பைத் தொடங்க முடியவில்லை.',
  'Nothing due': 'பாக்கி இல்லை',
  'Call': 'அழை',
  'Remind': 'நினைவூட்டு',
  'No bills for this customer yet.':
      'இந்த வாடிக்கையாளருக்கு இன்னும் பில் இல்லை.',

  // Signed-in devices
  'Your server needs an update to list signed-in devices.':
      'உள்நுழைந்த சாதனங்களைக் காட்ட உங்கள் சர்வரைப் புதுப்பிக்க வேண்டும்.',
  'Sign out {name}?': '{name}-ஐ வெளியேற்றவா?',
  'It will need the email and password to sign in again. Sales already sent stay on the server.': 'மீண்டும் உள்நுழைய மின்னஞ்சலும் கடவுச்சொல்லும் தேவைப்படும். ஏற்கனவே அனுப்பிய விற்பனைகள் சர்வரில் இருக்கும்.',
  'Cancel': 'ரத்து செய்',
  'Sign out': 'வெளியேறு',
  'Signed out of {name}': '{name} வெளியேற்றப்பட்டது',
  'Signed-in devices': 'உள்நுழைந்த சாதனங்கள்',
  'Phones and browsers signed in with your account. Sign out any you no longer use.': 'உங்கள் கணக்கில் உள்நுழைந்துள்ள போன்களும் பிரவுசர்களும். இனி பயன்படுத்தாதவற்றை வெளியேற்றுங்கள்.',
  'Web browser': 'வெப் பிரவுசர்',
  'This phone': 'இந்த போன்',
  'In use': 'பயன்பாட்டில்',
  'Not used yet': 'இன்னும் பயன்படுத்தவில்லை',
  'Used today': 'இன்று பயன்படுத்தியது',
  'Used yesterday': 'நேற்று பயன்படுத்தியது',
  'Used {date}': '{date} அன்று பயன்படுத்தியது',

  // More
  'Sign out of AI Billing?': 'AI Billing-இலிருந்து வெளியேறவா?',
  'Bills already saved stay on the server.':
      'ஏற்கனவே சேமித்த பில்கள் சர்வரில் இருக்கும்.',
  '{n} sale is still on this phone, waiting for internet. It stays here and sends the next time someone signs in to this shop on this phone.': '{n} விற்பனை இணையத்துக்காக இன்னும் இந்த போனில் காத்திருக்கிறது. இந்த போனில் இந்தக் கடைக்கு அடுத்த முறை யாராவது உள்நுழையும்போது அது அனுப்பப்படும்.',
  '{n} sales are still on this phone, waiting for internet. They stay here and send the next time someone signs in to this shop on this phone.': '{n} விற்பனைகள் இணையத்துக்காக இன்னும் இந்த போனில் காத்திருக்கின்றன. இந்த போனில் இந்தக் கடைக்கு அடுத்த முறை யாராவது உள்நுழையும்போது அவை அனுப்பப்படும்.',
  'Switch shop': 'கடையை மாற்று',
  'Open the full web app': 'முழு வெப் ஆப்பைத் திற',
  'Reports, GST returns, settings and more':
      'அறிக்கைகள், GST ரிட்டர்ன்கள், அமைப்புகள் மற்றும் பல',
  'Bluetooth printer': 'Bluetooth பிரிண்டர்',
  'Not set up yet': 'இன்னும் அமைக்கவில்லை',
  'Sales saved on this phone': 'இந்த போனில் சேமித்த விற்பனைகள்',
  'All sent': 'எல்லாம் அனுப்பப்பட்டது',
  '{n} waiting for internet': '{n} இணையத்துக்காகக் காத்திருக்கின்றன',
  'Cashier shift': 'காசாளர் ஷிஃப்ட்',
  'Open since {time}': '{time} முதல் திறந்துள்ளது',
  'Not open': 'திறக்கவில்லை',
  'Sign out an old or lost phone': 'பழைய அல்லது தொலைந்த போனை வெளியேற்றுங்கள்',
  'Language': 'மொழி',

  // New bill
  'No item has barcode {code}. Add it to the item on the web app.': '{code} பார்கோடு கொண்ட பொருள் இல்லை. வெப் ஆப்பில் அந்தப் பொருளில் சேர்க்கவும்.',
  '{item} added ({n} in bill)': '{item} சேர்க்கப்பட்டது (பில்லில் {n})',
  'Close': 'மூடு',
  'Tap to add a customer': 'வாடிக்கையாளரைச் சேர்க்கத் தட்டுங்கள்',
  'Remove customer': 'வாடிக்கையாளரை நீக்கு',
  'Search items or type a barcode':
      'பொருட்களைத் தேடுங்கள் அல்லது பார்கோடை உள்ளிடுங்கள்',
  'Scan barcode': 'பார்கோடை ஸ்கேன் செய்',
  'Clear': 'அழி',
  'No internet. Showing items saved {when}. Cash, UPI and card sales are kept on the phone and sent later.': 'இணையம் இல்லை. {when} சேமித்த பொருட்கள் காட்டப்படுகின்றன. ரொக்கம், UPI, கார்டு விற்பனைகள் போனில் வைக்கப்பட்டு பின்னர் அனுப்பப்படும்.',
  'No items yet. Add products on the web app and pull to refresh.': 'இன்னும் பொருட்கள் இல்லை. வெப் ஆப்பில் பொருட்களைச் சேர்த்து, புதுப்பிக்க கீழே இழுங்கள்.',
  'No item matches your search.': 'உங்கள் தேடலுக்கு பொருள் இல்லை.',
  '{n} in stock': 'கையிருப்பு {n}',
  '{n} item': '{n} பொருள்',
  '{n} items': '{n} பொருட்கள்',
  'Charge': 'கட்டணம் வாங்கு',
  'One less': 'ஒன்று குறை',
  'One more': 'ஒன்று கூட்டு',
  'Others': 'மற்றவை',

  // Payment
  'No internet right now. Try again, or keep this sale on the phone and it will be sent by itself when the internet is back.': 'இப்போது இணையம் இல்லை. மீண்டும் முயலுங்கள், அல்லது இந்த விற்பனையைப் போனில் வையுங்கள்; இணையம் வந்ததும் தானாக அனுப்பப்படும்.',
  'Could not save on this phone. Please try again.':
      'இந்த போனில் சேமிக்க முடியவில்லை. மீண்டும் முயலுங்கள்.',
  'Payment': 'கட்டணம்',
  'Includes about {amount} GST': 'சுமார் {amount} GST உட்பட',
  'How is the customer paying?': 'வாடிக்கையாளர் எப்படிச் செலுத்துகிறார்?',
  'Cash': 'ரொக்கம்',
  'UPI': 'UPI',
  'Card': 'கார்டு',
  'Bank': 'வங்கி',
  'Cheque': 'காசோலை',
  'Add your shop UPI ID on the web app (Settings > Business) to show a QR here. You can still take UPI and tap Complete sale.': 'இங்கே QR காட்ட, வெப் ஆப்பில் (Settings > Business) உங்கள் கடையின் UPI ID-ஐச் சேர்க்கவும். இப்போதும் UPI வாங்கி விற்பனையை முடி-ஐத் தட்டலாம்.',
  'Scan with any UPI app to pay {amount}':
      '{amount} செலுத்த எந்த UPI ஆப்பிலும் ஸ்கேன் செய்யுங்கள்',
  'Keep on phone, send later': 'போனில் வை, பின்னர் அனுப்பு',
  'Complete sale · {amount}': 'விற்பனையை முடி · {amount}',
  'Customer will pay later': 'வாடிக்கையாளர் பின்னர் செலுத்துவார்',
  'Enter the amount received.': 'பெற்ற தொகையை உள்ளிடுங்கள்.',
  'That is more than the {amount} due on this bill.':
      'இது இந்த பில்லின் பாக்கி {amount}-ஐ விட அதிகம்.',
  '{amount} due on {bill}': '{bill}-இல் {amount} பாக்கி',
  'this bill': 'இந்த பில்',
  'Amount received': 'பெற்ற தொகை',
  'UPI reference (optional)': 'UPI குறிப்பு எண் (விருப்பம்)',
  'Reference (optional)': 'குறிப்பு எண் (விருப்பம்)',
  'Save payment': 'கட்டணத்தைச் சேமி',

  // Printer
  'Bluetooth is off. Turn it on and try again.':
      'Bluetooth அணைந்துள்ளது. இயக்கி மீண்டும் முயலுங்கள்.',
  'AI Billing needs the Nearby devices permission to reach the printer.': 'பிரிண்டரை அணுக AI Billing-க்கு அருகிலுள்ள சாதனங்கள் (Nearby devices) அனுமதி தேவை.',
  'This phone has no Bluetooth.': 'இந்த போனில் Bluetooth இல்லை.',
  'Could not reach the printer. Check it is on, charged and near the phone.': 'பிரிண்டரை அணுக முடியவில்லை. அது இயங்குகிறதா, சார்ஜ் உள்ளதா, போனுக்கு அருகில் உள்ளதா எனப் பாருங்கள்.',
  'The printer stopped before the bill finished printing.':
      'பில் அச்சிட்டு முடியும் முன் பிரிண்டர் நின்றுவிட்டது.',
  'The printer did not respond.': 'பிரிண்டர் பதில் தரவில்லை.',
  'Printing works on Android phones.':
      'அச்சிடுதல் Android போன்களில் மட்டும் இயங்கும்.',
  'Choose your Bluetooth printer in More > Bluetooth printer first.': 'முதலில் மேலும் > Bluetooth பிரிண்டர் என்பதில் உங்கள் பிரிண்டரைத் தேர்ந்தெடுங்கள்.',
  'The server sent an empty receipt.': 'சர்வர் வெற்று ரசீதை அனுப்பியது.',
  'Test page sent': 'சோதனைப் பக்கம் அனுப்பப்பட்டது',
  'Look again': 'மீண்டும் தேடு',
  "Turn the printer on and pair it once in your phone's Bluetooth settings (the PIN is usually 0000 or 1234). Then pick it here.": 'பிரிண்டரை இயக்கி, போனின் Bluetooth அமைப்புகளில் ஒருமுறை இணைக்கவும் (PIN பொதுவாக 0000 அல்லது 1234). பிறகு இங்கே தேர்ந்தெடுங்கள்.',
  'No paired printers yet. Pair your printer in Bluetooth settings, then tap Look again.': 'இணைத்த பிரிண்டர் இன்னும் இல்லை. Bluetooth அமைப்புகளில் பிரிண்டரை இணைத்து, மீண்டும் தேடு-ஐத் தட்டுங்கள்.',
  'Print every sale': 'ஒவ்வொரு விற்பனையையும் அச்சிடு',
  'The bill prints as soon as the sale is complete':
      'விற்பனை முடிந்தவுடன் பில் அச்சாகும்',
  'Print a test page': 'சோதனைப் பக்கத்தை அச்சிடு',
  'Stop using this printer': 'இந்த பிரிண்டரை நிறுத்து',
  'Works with 58 mm Bluetooth receipt printers such as the PSF588 and SC588.':
      'PSF588, SC588 போன்ற 58 mm Bluetooth ரசீது பிரிண்டர்களுடன் இயங்கும்.',
  'Settings': 'அமைப்புகள்',

  // Scanner
  'Scan items': 'பொருட்களை ஸ்கேன் செய்',
  'Torch': 'டார்ச்',
  'Point the camera at an item barcode':
      'கேமராவைப் பொருளின் பார்கோடு நோக்கிக் காட்டுங்கள்',
  'Done · {n} item added': 'முடிந்தது · {n} பொருள் சேர்க்கப்பட்டது',
  'Done · {n} items added': 'முடிந்தது · {n} பொருட்கள் சேர்க்கப்பட்டன',
  'AI Billing needs the camera to scan barcodes. Allow Camera for AI Billing in your phone settings, then try again.': 'பார்கோடு ஸ்கேன் செய்ய AI Billing-க்கு கேமரா தேவை. போன் அமைப்புகளில் AI Billing-க்கு கேமராவை அனுமதித்து மீண்டும் முயலுங்கள்.',
  'The camera could not start. Close other camera apps and try again.':
      'கேமரா தொடங்கவில்லை. மற்ற கேமரா ஆப்களை மூடி மீண்டும் முயலுங்கள்.',

  // Cashier shift
  'Enter the cash as a number': 'ரொக்கத்தை எண்ணாக உள்ளிடுங்கள்',
  'Shift open. Sales now count in it.':
      'ஷிஃப்ட் திறந்தது. இனி விற்பனைகள் இதில் சேரும்.',
  'Enter the cash counted as a number': 'எண்ணிய ரொக்கத்தை எண்ணாக உள்ளிடுங்கள்',
  'Close this shift?': 'இந்த ஷிஃப்டை மூடவா?',
  'Expected in drawer: {amount}': 'டிராயரில் இருக்க வேண்டியது: {amount}',
  'Counted: {amount}': 'எண்ணியது: {amount}',
  "{n} sale is still on this phone and won't count in this shift.":
      '{n} விற்பனை இன்னும் இந்த போனில் உள்ளது, இந்த ஷிஃப்டில் சேராது.',
  "{n} sales are still on this phone and won't count in this shift.":
      '{n} விற்பனைகள் இன்னும் இந்த போனில் உள்ளன, இந்த ஷிஃப்டில் சேராது.',
  'Close shift': 'ஷிஃப்டை மூடு',
  'Your server needs an update before shifts can be kept on the phone.':
      'போனில் ஷிஃப்ட் வைக்க உங்கள் சர்வரைப் புதுப்பிக்க வேண்டும்.',
  'Open a shift with the cash in the drawer. Sales on this phone then count in it, and closing it shows whether the cash matches.': 'டிராயரில் உள்ள ரொக்கத்துடன் ஷிஃப்டைத் திறங்கள். இந்த போனின் விற்பனைகள் அதில் சேரும்; மூடும்போது ரொக்கம் சரியாக உள்ளதா எனத் தெரியும்.',
  'Cash in drawer now': 'இப்போது டிராயரில் உள்ள ரொக்கம்',
  'Opening…': 'திறக்கிறது…',
  'Open shift': 'ஷிஃப்டைத் திற',
  'Cash sales': 'ரொக்க விற்பனை',
  'Other': 'மற்றவை',
  'Opening cash': 'தொடக்க ரொக்கம்',
  'Cash expected in drawer': 'டிராயரில் இருக்க வேண்டிய ரொக்கம்',
  '{n} sale is still on this phone': '{n} விற்பனை இன்னும் இந்த போனில் உள்ளது',
  '{n} sales are still on this phone':
      '{n} விற்பனைகள் இன்னும் இந்த போனில் உள்ளன',
  'Send them before closing so they count here.':
      'இதில் சேர, மூடும் முன் அவற்றை அனுப்புங்கள்.',
  'Cash counted in drawer': 'டிராயரில் எண்ணிய ரொக்கம்',
  'Note (optional)': 'குறிப்பு (விருப்பம்)',
  'Please wait…': 'காத்திருங்கள்…',
  'Shift closed': 'ஷிஃப்ட் மூடப்பட்டது',
  'Cash matches': 'ரொக்கம் சரியாக உள்ளது',
  'Short by {amount}': '{amount} குறைவு',
  'Over by {amount}': '{amount} அதிகம்',

  // Sales waiting on the phone
  '{n} sale sent': '{n} விற்பனை அனுப்பப்பட்டது',
  '{n} sales sent': '{n} விற்பனைகள் அனுப்பப்பட்டன',
  '{n} sale needs a look': '{n} விற்பனையைச் சரிபார்க்க வேண்டும்',
  '{n} sales need a look': '{n} விற்பனைகளைச் சரிபார்க்க வேண்டும்',
  'Still no internet. They will send later.':
      'இன்னும் இணையம் இல்லை. பின்னர் அனுப்பப்படும்.',
  '{sent} sent, {left} still waiting':
      '{sent} அனுப்பப்பட்டது, {left} இன்னும் காத்திருக்கின்றன',
  'Remove this sale?': 'இந்த விற்பனையை நீக்கவா?',
  'The {amount} sale to {customer} will not reach your books. Only remove it if you have entered it another way.': '{customer}-க்கான {amount} விற்பனை உங்கள் கணக்கில் சேராது. வேறு வழியில் பதிவு செய்திருந்தால் மட்டும் நீக்குங்கள்.',
  'Keep': 'வை',
  'Remove': 'நீக்கு',
  'Saved on this phone': 'இந்த போனில் சேமித்தவை',
  'Every sale has reached the server.':
      'எல்லா விற்பனைகளும் சர்வரை அடைந்துவிட்டன.',
  '{n} sale': '{n} விற்பனை',
  '{n} sales': '{n} விற்பனைகள்',
  'These send by themselves when the internet is back. Each one gets its bill number from the server then.': 'இணையம் வந்ததும் இவை தானாக அனுப்பப்படும். அப்போது ஒவ்வொன்றுக்கும் சர்வரிலிருந்து பில் எண் கிடைக்கும்.',
  'Try sending again': 'மீண்டும் அனுப்ப முயல்',
  'Not accepted: {reason}': 'ஏற்கப்படவில்லை: {reason}',
  'the server turned it down': 'சர்வர் நிராகரித்தது',
  'Waiting for internet': 'இணையத்துக்காகக் காத்திருக்கிறது',
  'Remove this sale': 'இந்த விற்பனையை நீக்கு',
  'Try again': 'மீண்டும் முயல்',
};
