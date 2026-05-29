public with sharing class OpportunityPipelineController {
    // The date field used for filtering
    private static final String DATE_FIELD = 'CreatedDate';

    // ✅ Helper method to safely convert DateTime to SOQL literal (UTC)
    private static String toSoqlDateTimeLiteral(DateTime dt) {
        if (dt == null) return null;
        return dt.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\'');
    }

    // ✅ Get tab record counts
    @AuraEnabled(cacheable=true)
public static Map<String, PipelineMetrics> getCounts(Date startDate, Date endDate) {

    // Build datetime range
    DateTime startDt = (startDate != null)
        ? DateTime.newInstance(startDate.year(), startDate.month(), startDate.day(), 0, 0, 0)
        : null;

    DateTime endDt = (endDate != null)
        ? DateTime.newInstance(endDate.year(), endDate.month(), endDate.day(), 23, 59, 59)
        : null;

    String baseFilter = ' FROM Opportunity WHERE StageName NOT IN (\'Closed Won\', \'Closed Lost\')';
    String dateWhere = '';

    if (startDt != null && endDt != null) {
        dateWhere = ' AND ' + DATE_FIELD + ' >= ' + toSoqlDateTimeLiteral(startDt) +
                    ' AND ' + DATE_FIELD + ' <= ' + toSoqlDateTimeLiteral(endDt);
    } else if (startDt != null) {
        dateWhere = ' AND ' + DATE_FIELD + ' >= ' + toSoqlDateTimeLiteral(startDt);
    } else if (endDt != null) {
        dateWhere = ' AND ' + DATE_FIELD + ' <= ' + toSoqlDateTimeLiteral(endDt);
    }

    Map<String, PipelineMetrics> result = new Map<String, PipelineMetrics>();
    AggregateResult ar;

    // -------- NEW (COUNT ONLY) --------
Integer newCount = Database.countQuery(
    'SELECT COUNT()' +
    baseFilter +
    ' AND Type = \'New\'' +
    dateWhere
);

result.put('new', new PipelineMetrics(newCount, 0));

// -------- EXISTING (COUNT ONLY) --------
Integer existingCount = Database.countQuery(
    'SELECT COUNT()' +
    baseFilter +
    ' AND Type = \'Existing\'' +
    dateWhere
);

result.put('existing', new PipelineMetrics(existingCount, 0));


    
    
    // ---------------- NEW LUMPSUM ----------------
    ar = (AggregateResult) Database.query(
        'SELECT COUNT(Id) cnt, SUM(Investment_Amount__c) amt' +
        baseFilter +
        ' AND Type = \'New\' AND Investment_Type__c = \'Lumpsum\'' +
        dateWhere
    )[0];

    result.put(
        'newLumpsum',
        new PipelineMetrics(
            (Integer) ar.get('cnt'),
            (Decimal) ar.get('amt') == null ? 0 : (Decimal) ar.get('amt')
        )
    );


    // ---------------- EXISTING LUMPSUM ----------------
    ar = (AggregateResult) Database.query(
        'SELECT COUNT(Id) cnt, SUM(Investment_Amount__c) amt' +
        baseFilter +
        ' AND Type = \'Existing\' AND Investment_Type__c = \'Lumpsum\'' +
        dateWhere
    )[0];

    result.put(
        'existingLumpsum',
        new PipelineMetrics(
            (Integer) ar.get('cnt'),
            (Decimal) ar.get('amt') == null ? 0 : (Decimal) ar.get('amt')
        )
    );

    // ---------------- NEW SIP ----------------
    ar = (AggregateResult) Database.query(
        'SELECT COUNT(Id) cnt, SUM(SIP__c) amt' +
        baseFilter +
        ' AND Type = \'New\' AND Investment_Type__c = \'SIP\' AND SIP__c != null' +
        dateWhere
    )[0];

    result.put(
        'newSip',
        new PipelineMetrics(
            (Integer) ar.get('cnt'),
            (Decimal) ar.get('amt') == null ? 0 : (Decimal) ar.get('amt')
        )
    );

    // ---------------- EXISTING SIP ----------------
    ar = (AggregateResult) Database.query(
        'SELECT COUNT(Id) cnt, SUM(SIP__c) amt' +
        baseFilter +
        ' AND Type = \'Existing\' AND Investment_Type__c = \'SIP\' AND SIP__c != null' +
        dateWhere
    )[0];

    result.put(
        'existingSip',
        new PipelineMetrics(
            (Integer) ar.get('cnt'),
            (Decimal) ar.get('amt') == null ? 0 : (Decimal) ar.get('amt')
        )
    );

    return result;
}


    // ✅ Get list of opportunities for a selected tab
    @AuraEnabled
    public static List<sObject> getOpportunities(String tabKey, Date startDate, Date endDate, List<String> fieldList, Integer limitSize, Integer offsetSize) {
        if (String.isBlank(tabKey)) {
            throw new AuraHandledException('tabKey required');
        }

        DateTime startDt = (startDate != null) ? DateTime.newInstance(startDate.year(), startDate.month(), startDate.day(), 0, 0, 0) : null;
        DateTime endDt   = (endDate != null) ? DateTime.newInstance(endDate.year(), endDate.month(), endDate.day(), 23, 59, 59) : null;

        if (fieldList == null || fieldList.isEmpty()) {
            fieldList = new List<String>{
                'Id','Name','Account.Name','StageName','Type',
                'Amount','CloseDate','Investment_Type__c','SIP__c','CreatedDate'
            };
        }

        String baseFilter = ' WHERE StageName NOT IN (\'Closed Won\', \'Closed Lost\')';
        String dateWhere = '';

        if (startDt != null && endDt != null) {
            dateWhere = ' AND ' + DATE_FIELD + ' >= ' + toSoqlDateTimeLiteral(startDt) +
                        ' AND ' + DATE_FIELD + ' <= ' + toSoqlDateTimeLiteral(endDt);
        } else if (startDt != null) {
            dateWhere = ' AND ' + DATE_FIELD + ' >= ' + toSoqlDateTimeLiteral(startDt);
        } else if (endDt != null) {
            dateWhere = ' AND ' + DATE_FIELD + ' <= ' + toSoqlDateTimeLiteral(endDt);
        }

        String tabFilter = '';
        if (tabKey == 'new') {
            tabFilter = ' AND Type = \'New\' ';
        } else if (tabKey == 'existing') {
            tabFilter = ' AND Type = \'Existing\' ';
        } else if (tabKey == 'newLumpsum') {
            tabFilter = ' AND Type = \'New\' AND Investment_Type__c = \'Lumpsum\' ';
        } else if (tabKey == 'existingLumpsum') {
            tabFilter = ' AND Type = \'Existing\' AND Investment_Type__c = \'Lumpsum\' ';
        } else if (tabKey == 'newSip') {
            tabFilter = ' AND Type = \'New\' AND Investment_Type__c = \'SIP\' AND SIP__c != null ';
        } else if (tabKey == 'existingSip') {
            tabFilter = ' AND Type = \'Existing\' AND Investment_Type__c = \'SIP\' AND SIP__c != null ';
        } else {
            throw new AuraHandledException('Unknown tabKey: ' + tabKey);
        }

        // Enforce Field-Level Security (FLS)
    // Enforce Field-Level Security (FLS) - improved for relationship fields
List<String> allowedFields = new List<String>();
Map<String, Schema.SObjectField> oppFieldsMap = Schema.sObjectType.Opportunity.fields.getMap();

for (String f : fieldList) {
    if (f == null) continue;

    if (f.contains('.')) {
        List<String> parts = f.split('\\.');
        String top = parts[0]; // e.g. 'Account'
        // detect lookup API name on Opportunity (e.g. Account -> AccountId)
        String lookupApi = top.endsWith('Id') ? top : top + 'Id';

        // if Opportunity has the lookup (AccountId) and it's accessible
        if (oppFieldsMap.containsKey(lookupApi) && oppFieldsMap.get(lookupApi).getDescribe().isAccessible()) {
            // now check the child object's field FLS
            if (parts.size() > 1) {
                String childField = parts[1]; // e.g. 'Name'
                // currently only handle Account relationship; generalize as needed
                if (top == 'Account') {
                    if (Schema.sObjectType.Account.fields.getMap().containsKey(childField) &&
                        Schema.sObjectType.Account.fields.getMap().get(childField).getDescribe().isAccessible()) {
                        allowedFields.add(f);
                    }
                } else {
                    // generic: if you have other relationship objects, add similar checks here
                    allowedFields.add(f); // or tighten by checking child object describe if available
                }
            }
        }
    } else {
        if (oppFieldsMap.containsKey(f) && oppFieldsMap.get(f).getDescribe().isAccessible()) {
            allowedFields.add(f);
        }
    }
}


        if (allowedFields.isEmpty()) {
            throw new AuraHandledException('No accessible fields in request');
        }

        String finalSelect = String.join(allowedFields, ',');
        String limitClause = (limitSize != null && limitSize > 0) ? ' LIMIT ' + limitSize : '';
        String offsetClause = (offsetSize != null && offsetSize > 0) ? ' OFFSET ' + offsetSize : '';

        String finalSoql = 'SELECT ' + finalSelect + ' FROM Opportunity' + baseFilter + tabFilter + dateWhere + 
                           ' ORDER BY CreatedDate DESC' + limitClause + offsetClause;

        return Database.query(finalSoql);
    }
}