public class WhatsAppAttachmentUploader implements Queueable, Database.AllowsCallouts {

    private Id     messageId;
    private String toPhone;
    private String messageBody;
    private String fileName;
    private String mimeType;
    private String metaMediaType;
    private String phoneNumberId;

    public WhatsAppAttachmentUploader(
        Id     messageId,
        String toPhone,
        String messageBody,
        String fileName,
        String mimeType,
        String metaMediaType,
        String phoneNumberId
    ) {
        this.messageId     = messageId;
        this.toPhone       = toPhone;
        this.messageBody   = messageBody;
        this.fileName      = fileName;
        this.mimeType      = mimeType;
        this.metaMediaType = metaMediaType;
        this.phoneNumberId = phoneNumberId;
    }

    public static void uploadAsync(
        Id     messageId,
        String toPhone,
        String messageBody,
        String fileName,
        String mimeType,
        String metaMediaType,
        String phoneNumberId
    ) {
        System.enqueueJob(new WhatsAppAttachmentUploader(
            messageId, toPhone, messageBody,
            fileName, mimeType, metaMediaType, phoneNumberId
        ));
    }

    public void execute(QueueableContext ctx) {
        String errorDetail = '';
        try {
            WhatsApp_Config__mdt cfg = WhatsApp_Config__mdt.getInstance('Default');
            String accessToken = cfg.Access_Token__c;

            if (String.isBlank(accessToken)) {
                updateError('Access token missing'); return;
            }

            // ── Load file ─────────────────────────────────────────────
            List<ContentDocumentLink> links = [
                SELECT ContentDocument.LatestPublishedVersionId
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :messageId LIMIT 1
            ];
            if (links.isEmpty()) {
                updateError('No file found'); return;
            }

            ContentVersion cv = [
                SELECT VersionData FROM ContentVersion
                WHERE Id = :links[0].ContentDocument.LatestPublishedVersionId
                LIMIT 1
            ];
            Blob fileBlob = cv.VersionData;
            errorDetail = 'File loaded: ' + fileBlob.size() + ' bytes';

            // ── Build multipart with correct CRLF ─────────────────────
            String CRLF = String.fromCharArray(new List<Integer>{ 13, 10 });
            String boundary = 'WAB' + String.valueOf(Datetime.now().getTime());

            String header =
                '--' + boundary + CRLF +
                'Content-Disposition: form-data; name="messaging_product"' + CRLF + CRLF +
                'whatsapp' + CRLF +
                '--' + boundary + CRLF +
                'Content-Disposition: form-data; name="type"' + CRLF + CRLF +
                mimeType + CRLF +
                '--' + boundary + CRLF +
                'Content-Disposition: form-data; name="file"; filename="' + fileName + '"' + CRLF +
                'Content-Type: ' + mimeType + CRLF + CRLF;

            String footer = CRLF + '--' + boundary + '--' + CRLF;

            // ── Safe binary join ──────────────────────────────────────
            Blob paddedHeader = padTo3(Blob.valueOf(header));
            Blob paddedFile   = padTo3(fileBlob);

            String h64 = EncodingUtil.base64Encode(paddedHeader)
                         .removeEnd('=').removeEnd('=');
            String f64 = EncodingUtil.base64Encode(paddedFile)
                         .removeEnd('=').removeEnd('=');
            String c64 = EncodingUtil.base64Encode(Blob.valueOf(footer));

            Blob body = EncodingUtil.base64Decode(h64 + f64 + c64);
            errorDetail = 'Body built: ' + body.size() + ' bytes';

            // ── Upload to Meta ────────────────────────────────────────
            HttpRequest uploadReq = new HttpRequest();
            uploadReq.setEndpoint('https://graph.facebook.com/v25.0/'
                                + phoneNumberId + '/media');
            uploadReq.setMethod('POST');
            uploadReq.setHeader('Authorization', 'Bearer ' + accessToken);
            uploadReq.setHeader('Content-Type',
                                'multipart/form-data; boundary=' + boundary);
            uploadReq.setBodyAsBlob(body);
            uploadReq.setTimeout(60000);

            HttpResponse uploadRes = new Http().send(uploadReq);
            errorDetail = 'Upload: ' + uploadRes.getStatusCode()
                        + ' — ' + uploadRes.getBody();

            if (uploadRes.getStatusCode() != 200) {
                updateError(errorDetail); return;
            }

            Map<String, Object> uploadBody =
                (Map<String, Object>) JSON.deserializeUntyped(uploadRes.getBody());
            String metaMediaId = String.valueOf(uploadBody.get('id'));
            errorDetail = 'Upload OK — mediaId: ' + metaMediaId;

            // ── Send message ──────────────────────────────────────────
            Map<String, Object> mediaObj = new Map<String, Object>{
                'id' => metaMediaId
            };
            if (metaMediaType == 'document') {
                mediaObj.put('filename', fileName);
            }
            if (String.isNotBlank(messageBody)) {
                mediaObj.put('caption', messageBody);
            }

            Map<String, Object> payload = new Map<String, Object>{
                'messaging_product' => 'whatsapp',
                'recipient_type'    => 'individual',
                'to'                => toPhone,
                'type'              => metaMediaType,
                metaMediaType       => mediaObj
            };

            HttpRequest sendReq = new HttpRequest();
            sendReq.setEndpoint('callout:Meta_Graph_API/v25.0/'
                              + phoneNumberId + '/messages');
            sendReq.setMethod('POST');
            sendReq.setHeader('Content-Type', 'application/json');
            sendReq.setBody(JSON.serialize(payload));
            sendReq.setTimeout(15000);

            HttpResponse sendRes = new Http().send(sendReq);
            errorDetail = 'Send: ' + sendRes.getStatusCode()
                        + ' — ' + sendRes.getBody();

            String wamid  = '';
            String status = 'Failed';

            if (sendRes.getStatusCode() == 200) {
                Map<String, Object> sendBody =
                    (Map<String, Object>) JSON.deserializeUntyped(sendRes.getBody());
                if (sendBody.containsKey('messages')) {
                    List<Object> msgs = (List<Object>) sendBody.get('messages');
                    if (!msgs.isEmpty()) {
                        wamid  = String.valueOf(
                            ((Map<String,Object>)msgs[0]).get('id'));
                        status = 'Sent';
                    }
                }
            }

            update new WhatsApp_Message__c(
                Id                     = messageId,
                Status__c              = status,
                WhatsApp_Message_Id__c = wamid,
                Media_Id__c            = metaMediaId,
                WhatsApp_Response__c   = sendRes.getBody()
            );

        } catch (Exception e) {
            updateError('EXCEPTION at [' + errorDetail + ']: '
                + e.getMessage() + ' | ' + e.getStackTraceString());
        }
    }

    private Blob padTo3(Blob b) {
        Integer rem = Math.mod(b.size(), 3);
        if (rem == 0) return b;
        Integer needed = 3 - rem;
        String b64 = EncodingUtil.base64Encode(b);
        String nullPad = needed == 1 ? 'AA==' : 'AAA=';
        String combined = b64.removeEnd('=').removeEnd('=') + nullPad;
        return EncodingUtil.base64Decode(combined);
    }

    private void updateError(String msg) {
        System.debug('WhatsAppAttachmentUploader: ' + msg);
        update new WhatsApp_Message__c(
            Id               = messageId,
            Status__c        = 'Failed',
            Error_Message__c = msg.left(1000)
        );
    }
}