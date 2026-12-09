public class GmailEmailSaver {

    public static void saveEmail(String messageId) {

        HttpRequest req = new HttpRequest();

        req.setEndpoint(
            'callout:GmailNC/gmail/v1/users/me/messages/' +
            messageId + '?format=full'
        );

        req.setMethod('GET');

        Http http = new Http();
        HttpResponse res = http.send(req);

        if (res.getStatusCode() != 200) {
            System.debug('Gmail API Error: ' + res.getBody());
            return;
        }

        Map<String, Object> email =
            (Map<String, Object>) JSON.deserializeUntyped(res.getBody());

        Map<String, Object> payload =
            (Map<String, Object>) email.get('payload');

        String subject = '';
        String sender = '';
        String receivedDate = '';
        String emailBody = '';

        List<Object> headers =
            (List<Object>) payload.get('headers');

        if (headers != null) {
            for (Object item : headers) {

                Map<String, Object> header =
                    (Map<String, Object>) item;

                String name = (String) header.get('name');
                String value = (String) header.get('value');

                if (name == null || value == null) {
                    continue;
                }

                if (name.equalsIgnoreCase('Subject')) {
                    subject = value;
                }

                if (name.equalsIgnoreCase('From')) {

                    Matcher matcher = Pattern.compile(
                        '<([^<>]+)>'
                    ).matcher(value);

                    sender = matcher.find()
                        ? matcher.group(1).trim()
                        : value.trim();
                }

                if (name.equalsIgnoreCase('Date')) {
                    receivedDate = value;
                }
            }
        }

        // Only process likely Salesforce exception emails
        String lowerSubject = subject.toLowerCase();

        Boolean isExceptionEmail =
            lowerSubject.contains('apex script unhandled exception') ||
            lowerSubject.contains('flow error') ||
            lowerSubject.contains('unhandled fault') ||
            lowerSubject.contains('exception');

        if (!isExceptionEmail) {
            System.debug('Skipped non-exception email: ' + subject);
            return;
        }

        // Check duplicate
        List<Exception_Log__c> existing = [
            SELECT Id
            FROM Exception_Log__c
            WHERE Gmail_Message_ID__c = :messageId
            LIMIT 1
        ];

        if (!existing.isEmpty()) {
            System.debug('Email already exists.');
            return;
        }

        emailBody = extractBody(payload);

        if (emailBody != null && emailBody.length() > 32000) {
            emailBody = emailBody.substring(0, 32000);
        }

        Exception_Log__c log = new Exception_Log__c();

        log.Gmail_Message_ID__c = messageId;
        log.Email_Subject__c = subject;
        log.Sender_Email__c = sender;
        log.Email_Body__c = emailBody;

        insert log;

        System.debug('Salesforce exception email saved: ' + log.Id);
    }

    private static String extractBody(Map<String, Object> part) {

        String mimeType = (String) part.get('mimeType');

        Map<String, Object> body =
            (Map<String, Object>) part.get('body');

        if (body != null && body.get('data') != null &&
            mimeType == 'text/plain') {

            String encodedData = (String) body.get('data');

            encodedData = encodedData
                .replace('-', '+')
                .replace('_', '/');

            while (Math.mod(encodedData.length(), 4) != 0) {
                encodedData += '=';
            }

            return EncodingUtil.base64Decode(encodedData).toString();
        }

        List<Object> parts = (List<Object>) part.get('parts');

        if (parts != null) {
            for (Object item : parts) {

                Map<String, Object> child =
                    (Map<String, Object>) item;

                String result = extractBody(child);

                if (!String.isBlank(result)) {
                    return result;
                }
            }
        }

        return '';
    }
}