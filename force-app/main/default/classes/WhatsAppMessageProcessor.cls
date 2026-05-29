public class WhatsAppMessageProcessor implements Queueable {

    public class WebhookPayload {
        public List<Entry> entry;
    }
    public class Entry {
        public List<Change> changes;
    }
    public class Change {
        public ChangeValue value;
    }
    
    public class ContactProfile {
    public String name;
}

public class ContactInfo {
    public String wa_id;
    public ContactProfile profile;
}
    
    public class ChangeValue {
        public List<Message> messages;
        public List<MessageStatus> statuses;
        public List<ContactInfo> contacts;
    }
    public class Message {
        public String         id;
        public String         from_x;
        public String         type;
        public Long           timestamp;
        public TextBody       text;
        public MediaObject    image;
        public MediaObject    document;
        public MediaObject    video;
        public MediaObject    audio;
        public MediaObject    sticker;
        public LocationObject location;
        public ReactionObject reaction;
    }
    public class TextBody {
        public String body;
    }
public class MediaObject {
    public String id;
    public String mime_type;
    public String filename;
    public String caption;   // ← add this
}
    public class LocationObject {
        public Decimal latitude;
        public Decimal longitude;
        public String  name;
        public String  address;
    }
public class MessageStatus {
    public String id;
    public String status;
    public List<StatusError> errors;
}
    
public class ReactionObject {
    public String message_id;
    public String emoji;
}

public class StatusError {
    public Integer code;
    public String title;
    public String message;
}

    private String jsonBody;

    public WhatsAppMessageProcessor(String jsonBody) {
        this.jsonBody = jsonBody.replace('"from":', '"from_x":');
    }

    public void execute(QueueableContext ctx) {
        WebhookPayload payload;
        try {
            payload = (WebhookPayload) JSON.deserialize(jsonBody, WebhookPayload.class);
        } catch (Exception e) {
            System.debug('WhatsApp parse error: ' + e.getMessage());
            return;
        }

        if (payload == null || payload.entry == null) return;

        List<WhatsApp_Message__c> toInsert = new List<WhatsApp_Message__c>();
        List<WhatsApp_Message__c> toUpdate = new List<WhatsApp_Message__c>();

        for (Entry entry : payload.entry) {
            if (entry.changes == null) continue;
            for (Change change : entry.changes) {
                if (change.value == null) continue;
                if (change.value.messages != null) {
                    for (Message msg : change.value.messages) {
                        String profileName = null;

if (change.value.contacts != null &&
    !change.value.contacts.isEmpty() &&
    change.value.contacts[0].profile != null
) {
    profileName = change.value.contacts[0].profile.name;
}

WhatsApp_Message__c rec = buildInboundRecord(msg, profileName);
                        
                        if (rec != null) toInsert.add(rec);
                    }
                }
                if (change.value.statuses != null) {
                    for (MessageStatus st : change.value.statuses) {
                        WhatsApp_Message__c rec = buildStatusUpdate(st);
                        if (rec != null) toUpdate.add(rec);
                    }
                }
            }
        }

        if (!toInsert.isEmpty()) {
            insert toInsert;
            List<WhatsApp_Message__c> inserted = [
                SELECT Id, Media_Id__c, Media_Type__c
                FROM WhatsApp_Message__c
                WHERE Id IN :toInsert
            ];
            for (WhatsApp_Message__c rec : inserted) {
                if (String.isNotBlank(rec.Media_Id__c)) {
                    WhatsAppMediaFetcher.fetchAsync(rec.Id, rec.Media_Id__c, rec.Media_Type__c);
                }
            }
        }

        if (!toUpdate.isEmpty()) update toUpdate;
    }

private WhatsApp_Message__c buildInboundRecord(
    Message msg,
    String profileName
) {
        List<WhatsApp_Message__c> existing = [
            SELECT Id FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = :msg.id LIMIT 1
        ];
        if (!existing.isEmpty()) return null;

        String msgBody = '';
        String mediaId = '';

        if (msg.type == 'reaction' && msg.reaction != null) {

    List<WhatsApp_Message__c> original = [
        SELECT Id
        FROM WhatsApp_Message__c
        WHERE WhatsApp_Message_Id__c =
            :msg.reaction.message_id
        LIMIT 1
    ];

    if (!original.isEmpty()) {

        update new WhatsApp_Message__c(
            Id = original[0].Id,
            Reaction__c =
                msg.reaction.emoji
        );
    }

    return null;
}
        
        if (msg.type == 'text' && msg.text != null) {
            msgBody = msg.text.body;
} else if (msg.type == 'image' && msg.image != null) {
    mediaId = msg.image.id;
    msgBody = String.isNotBlank(msg.image.caption) ? msg.image.caption : '';

} else if (msg.type == 'video' && msg.video != null) {
    mediaId = msg.video.id;
    msgBody = String.isNotBlank(msg.video.caption) ? msg.video.caption : '';

} else if (msg.type == 'document' && msg.document != null) {
    mediaId = msg.document.id;
    // Show caption if present, otherwise filename
    msgBody = String.isNotBlank(msg.document.caption)
              ? msg.document.caption
              : (msg.document.filename != null ? msg.document.filename : '');

} else if (msg.type == 'audio' && msg.audio != null) {
    mediaId = msg.audio.id;
    msgBody = '';

} else if (msg.type == 'sticker' && msg.sticker != null) {
    mediaId = msg.sticker.id;
    msgBody = '';
    
}else if (msg.type == 'location' && msg.location != null) {
            msgBody = '[Location] Lat: ' + msg.location.latitude
                    + ' Lng: ' + msg.location.longitude
                    + (msg.location.name    != null ? ' — ' + msg.location.name    : '')
                    + (msg.location.address != null ? ', '  + msg.location.address : '');
        } else {
            msgBody = '[' + msg.type + ']';
        }

        String phone=normalizePhone(msg.from_x);
        
Id leadId    = findLead(phone);
Id contactId = findContact(phone);
Id oppId     = (contactId != null) ? findOpportunity(contactId) : null;

if (leadId == null && contactId == null) {

String customerName =
    String.isNotBlank(profileName)
    ? profileName
    : 'Fresh Lead - ' + phone;

    Lead l = new Lead(
        LastName = customerName,
        Company  = 'WhatsApp Prospect',
        Phone    = phone,
        Status   = 'New',
        LeadSource = 'WhatsApp'
    );

    insert l;

    leadId = l.Id;
}



        WhatsApp_Config__mdt cfg = WhatsApp_Config__mdt.getInstance('Default');

        return new WhatsApp_Message__c(
            WhatsApp_Message_Id__c = msg.id,
            Name = String.isNotBlank(msgBody) ? ( msgBody.length() > 80 ? msgBody.substring(0, 80) : msgBody ) : 'Media Message',
            Message_Body__c        = msgBody,
            Message_Type__c        = 'Inbound',
            Media_Type__c          = msg.type,
            Media_Id__c            = mediaId,
            Status__c              = 'Delivered',
            Timestamp__c           = DateTime.newInstance(msg.timestamp * 1000),
            From_Number__c         = phone,
            To_Number__c           = cfg.Business_Phone_Number__c,
            Lead__c                = leadId,
            Contact__c             = contactId,
            Opportunity__c         = oppId
        );
    }

private WhatsApp_Message__c buildStatusUpdate(MessageStatus st) {

    List<WhatsApp_Message__c> msgs=[
        SELECT Id
        FROM WhatsApp_Message__c
        WHERE WhatsApp_Message_Id__c=:st.id
        LIMIT 1
    ];

    if(msgs.isEmpty()){
        return null;
    }

    String sfStatus =
        st.status=='read'
        ? 'Read'
        : st.status=='delivered'
        ? 'Delivered'
        : st.status=='sent'
        ? 'Sent'
        : 'Failed';

    String errorMessage='';

    if(
        st.status=='failed' &&
        st.errors!=null &&
        !st.errors.isEmpty()
    ){

        StatusError err=
            st.errors[0];

        errorMessage=
            'Code='+
            err.code+
            ' Title='+
            err.title+
            ' Message='+
            err.message;
    }

    return new WhatsApp_Message__c(
        Id=msgs[0].Id,
        Status__c=sfStatus,
        Error_Message__c=errorMessage
    );
}

private Id findLead(String phone){

    phone=normalizePhone(phone);

    List<Lead> leads=[
        SELECT Id
        FROM Lead
        WHERE Phone=:phone
        LIMIT 1
    ];

    return leads.isEmpty()
        ? null
        : leads[0].Id;
}

private Id findContact(String phone){

    phone=normalizePhone(phone);

    List<Contact> contacts=[
        SELECT Id
        FROM Contact
        WHERE Phone=:phone
        LIMIT 1
    ];

    return contacts.isEmpty()
        ? null
        : contacts[0].Id;
}

    private Id findOpportunity(Id contactId) {
        List<OpportunityContactRole> roles = [
            SELECT OpportunityId FROM OpportunityContactRole
            WHERE ContactId = :contactId
            AND IsPrimary = true
            AND Opportunity.IsClosed = false
            ORDER BY Opportunity.LastModifiedDate DESC LIMIT 1
        ];
        return roles.isEmpty() ? null : roles[0].OpportunityId;
    }

private String normalizePhone(String phone) {
    if (String.isBlank(phone)) return '';
    String clean = phone.replaceAll('[^0-9]', '');
    // Only prepend country code if clearly a local number
    // 10 digits AND starts with 6,7,8,9 = Indian mobile
    if (clean.length() == 10 &&
        (clean.startsWith('6') || clean.startsWith('7') ||
         clean.startsWith('8') || clean.startsWith('9'))) {
        clean = '91' + clean;
    }
    return '+' + clean;
}
}