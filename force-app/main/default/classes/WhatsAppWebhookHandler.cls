@RestResource(urlMapping='/whatsapp/webhook/*')
global with sharing class WhatsAppWebhookHandler {

    @HttpGet
    global static void verifyWebhook() {
        RestRequest  req = RestContext.request;
        RestResponse res = RestContext.response;

        String mode      = req.params.get('hub.mode');
        String token     = req.params.get('hub.verify_token');
        String challenge = req.params.get('hub.challenge');

        WhatsApp_Config__mdt cfg = WhatsApp_Config__mdt.getInstance('Default');

        if (mode == 'subscribe' && token == cfg.Verify_Token__c) {
            res.statusCode   = 200;
            res.responseBody = Blob.valueOf(challenge);
        } else {
            res.statusCode = 403;
        }
    }

    @HttpPost
    global static void receiveMessage() {
        RestContext.response.statusCode = 200;
        try {
            String body = RestContext.request.requestBody.toString();
            System.enqueueJob(new WhatsAppMessageProcessor(body));
        } catch (Exception e) {
            System.debug('WhatsApp Webhook Error: ' + e.getMessage());
        }
    }
}