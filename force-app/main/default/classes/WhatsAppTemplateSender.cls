public class WhatsAppTemplateSender implements Queueable, Database.AllowsCallouts {

    private Id     messageId;
    private String toPhone;
    private String templateName;
    private String languageCode;
    private String phoneNumberId;

    public WhatsAppTemplateSender(Id messageId, String toPhone,
                                   String templateName, String languageCode,
                                   String phoneNumberId) {
        this.messageId     = messageId;
        this.toPhone       = toPhone;
        this.templateName  = templateName;
        this.languageCode  = languageCode;
        this.phoneNumberId = phoneNumberId;
    }

    public static void sendAsync(Id messageId, String toPhone,
                                  String templateName, String languageCode,
                                  String phoneNumberId) {
        System.enqueueJob(
            new WhatsAppTemplateSender(messageId, toPhone, templateName, languageCode, phoneNumberId)
        );
    }

    public void execute(QueueableContext ctx) {
        String endpoint = 'callout:Meta_Graph_API/v25.0/' + phoneNumberId + '/messages';

        Map<String, Object> payload = new Map<String, Object>{
            'messaging_product' => 'whatsapp',
            'to'                => toPhone,
            'type'              => 'template',
            'template'          => new Map<String, Object>{
                'name'     => templateName,
                'language' => new Map<String, Object>{
                    'code' => languageCode
                }
            }
        };

        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(payload));
        req.setTimeout(10000);

        String wamid    = '';
        String status   = 'Failed';
        String respBody = '';

        try {
            HttpResponse res = new Http().send(req);
            respBody = res.getBody();
            if (res.getStatusCode() == 200) {
                Map<String, Object> resp =
                    (Map<String, Object>) JSON.deserializeUntyped(respBody);
                if (resp.containsKey('messages')) {
                    List<Object> msgs = (List<Object>) resp.get('messages');
                    if (!msgs.isEmpty()) {
                        wamid  = String.valueOf(((Map<String,Object>)msgs[0]).get('id'));
                        status = 'Sent';
                    }
                }
            }
        } catch (Exception e) {
            respBody = e.getMessage();
        }

        update new WhatsApp_Message__c(
            Id                     = messageId,
            Status__c              = status,
            WhatsApp_Message_Id__c = wamid,
            WhatsApp_Response__c   = respBody
        );
    }
}