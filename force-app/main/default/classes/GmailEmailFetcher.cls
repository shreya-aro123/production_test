public class GmailEmailFetcher {

    public static void fetchEmails() {

        Http http = new Http();

        // 1. Fetch matching email IDs
        HttpRequest listReq = new HttpRequest();
        listReq.setEndpoint(
            'callout:GmailNC/gmail/v1/users/me/messages' +
            '?q=subject%3A%22Salesforce%20Exception%22&maxResults=10'
        );
        listReq.setMethod('GET');

        HttpResponse listRes = http.send(listReq);

        if (listRes.getStatusCode() != 200) {
            throw new CalloutException(
                'Gmail list error: ' + listRes.getBody()
            );
        }

        Map<String, Object> listData =
            (Map<String, Object>) JSON.deserializeUntyped(
                listRes.getBody()
            );

        List<Object> messages =
            (List<Object>) listData.get('messages');

        if (messages == null || messages.isEmpty()) {
            System.debug('No matching emails found.');
            return;
        }

        List<Exception_Log__c> records =
            new List<Exception_Log__c>();

        // 2. Fetch each complete email
        for (Object item : messages) {

            Map<String, Object> message =
                (Map<String, Object>) item;

            String messageId = (String) message.get('id');

            // Avoid duplicate records
            List<Exception_Log__c> existing = [
                SELECT Id
                FROM Exception_Log__c
                WHERE Gmail_Message_ID__c = :messageId
                LIMIT 1
            ];

            if (!existing.isEmpty()) {
                continue;
            }

            HttpRequest emailReq = new HttpRequest();
            emailReq.setEndpoint(
                'callout:GmailNC/gmail/v1/users/me/messages/' +
                messageId + '?format=full'
            );
            emailReq.setMethod('GET');

            HttpResponse emailRes = http.send(emailReq);

            if (emailRes.getStatusCode() != 200) {
                System.debug('Failed to fetch: ' + messageId);
                continue;
            }

            Map<String, Object> email =
                (Map<String, Object>) JSON.deserializeUntyped(
                    emailRes.getBody()
                );

            Map<String, Object> payload =
                (Map<String, Object>) email.get('payload');

            Map<String, String> headers =
                new Map<String, String>();

            List<Object> headerList =
                (List<Object>) payload.get('headers');

            for (Object h : headerList) {
                Map<String, Object> header =
                    (Map<String, Object>) h;

                headers.put(
                    ((String) header.get('name')).toLowerCase(),
                    (String) header.get('value')
                );
            }

            String emailBody = getBody(payload);

            // 3. Extract basic exception information
            String exceptionType = '';
            String apexClass = '';
            String exceptionMessage = '';
            String lineNumber = '';

            for (String line : emailBody.split('\n')) {

                String value = line.trim();

                if (value.startsWith('Exception Type:')) {
                    exceptionType =
                        value.substring('Exception Type:'.length()).trim();
                }
                else if (value.startsWith('Apex Class:')) {
                    apexClass =
                        value.substring('Apex Class:'.length()).trim();
                }
                else if (value.startsWith('Message:')) {
                    exceptionMessage =
                        value.substring('Message:'.length()).trim();
                }
                else if (value.startsWith('Line Number:')) {
                    lineNumber =
                        value.substring('Line Number:'.length()).trim();
                }
            }

            Exception_Log__c log = new Exception_Log__c();

            log.Gmail_Message_ID__c = messageId;
            log.Email_Subject__c = headers.get('subject');
            log.Sender_Email__c = headers.get('from');
            log.Email_Body__c = emailBody;
            log.Exception_Type__c = exceptionType;
            log.Apex_Class__c = apexClass;
            log.Exception_Message__c = exceptionMessage;

            if (String.isNotBlank(lineNumber) &&
                lineNumber.isNumeric()) {
                log.Line_Number__c = Decimal.valueOf(lineNumber);
            }

            String dateValue = headers.get('date');

            if (String.isNotBlank(dateValue)) {
                try {
                    log.Received_Date__c =
                        DateTime.valueOfGmt(
                            DateTime.parse(dateValue).formatGmt(
                                'yyyy-MM-dd HH:mm:ss'
                            )
                        );
                } catch (Exception ex) {
                    System.debug('Could not parse email date.');
                }
            }

            records.add(log);
        }

        // 4. Save emails in Salesforce
        if (!records.isEmpty()) {
            insert records;
            System.debug('Saved emails: ' + records.size());
        }
    }

    // Extract text from simple or multipart email bodies
    private static String getBody(Map<String, Object> part) {

        String result = '';

        Map<String, Object> body =
            (Map<String, Object>) part.get('body');

        if (body != null && body.get('data') != null) {

            String encoded = (String) body.get('data');
            encoded = encoded.replace('-', '+').replace('_', '/');

            while (Math.mod(encoded.length(), 4) != 0) {
                encoded += '=';
            }

            result += EncodingUtil.base64Decode(encoded).toString();
        }

        List<Object> parts = (List<Object>) part.get('parts');

        if (parts != null) {
            for (Object child : parts) {
                result += getBody(
                    (Map<String, Object>) child
                );
            }
        }

        return result;
    }
}