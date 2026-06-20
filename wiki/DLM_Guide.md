# DLM_Guide

## 文档信息
- **来源**: 群晖官方文档
- **提取时间**: 2026-06-20 22:15:19

## 内容摘要
> Synology Download Station Search Module Development Guide
> 
> 
> 
> 
>   Synology Download Station
>  Search Module Development Guide
> 
> 
> 
> 
> 2011-3-14
> 
> 
> 
> 2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.
> 
>                                                         1
> Synology Download Station Search Module Development Guide
> 
> 
>                                        United States and other          modification, extension, or
>                                        countries.                       addition to this warranty.
> 
>                                        Marvell is registered            Some states do not allow the
> Synology Inc.                          trademarks of Marvell            exclusion or limitation of
>                                        Semiconductor, Inc. or its       implied warranties or liability
> ® 2011 Synology Inc.                   subsidiaries in the United       for incidental or consequential
>                                        States and other countries.      damages, so the above
> All rights reserved.                                                    limitation or exclusion may not
>                                        Freescale is registered          apply to you. This warranty
> No part of this publication may        trademarks of Freescale          gives you specific legal rights,
> be reproduced, stored in a             Semiconductor, Inc. or its       and you may also have other
> retrieval system, or transmitted,      subsidiaries in the United       rights which vary from state to
> in any form or by any means,           States and other countries.      state.
> mechanical, electronic,
> photocopying, recording, or            Other products and company
> otherwise, without prior written       names mentioned herein are
> permission of Synology Inc.,           trademarks of their respective
> with the following exceptions:         holders.
> Any person is hereby
> authorized to store                    Even though Synology has
> documentation on a single              reviewed this document,
> computer for personal use only         SYNOLOGY MAKES NO
> and to print copies of                 WARRANTY OR
> documentation for personal             REPRESENTATION, EITHER
> use provided that the                  EXPRESS OR IMPLIED,
> documentation contains                 WITH RESPECT TO THIS
> Synology’s copyright notice.           DOCUMENT, ITS QUALITY,
>                                        ACCURACY,
> The Synology logo is a                 MERCHANTABILITY, OR
> trademark of Synology Inc.             FITNESS FOR A
>                                        PARTICULAR PURPOSE. AS
> No licenses, express or implied,       A RESULT, THIS DOCUMENT
> are granted with respect to any        IS PROVIDED “AS IS,” AND
> of the technology described in         YOU, THE READER, ARE
> this document. Synology                ASSUMING THE ENTIRE
> retains all intellectual property      RISK AS TO ITS QUALITY
> rights associated with the             AND ACCURACY. IN NO
> technology described in this           EVENT WILL SYNOLOGY BE
> document. This document is             LIABLE FOR DIRECT,
> intended to assist application         INDIRECT, SPECIAL,
> developers to develop                  INCIDENTAL, OR
> applications only for                  CONSEQUENTIAL
> Synology-labeled computers.            DAMAGES RESULTING
>                                        FROM ANY DEFECT OR
> Every effort has been made to
>                                        INACCURACY IN THIS
> ensure that the information in
>                                        DOCUMENT, even if advised
> this document is accurate.
>                                        of the possibility of such
> Synology is not responsible for
>                                        damages.
> typographical errors.
>                                        THE WARRANTY AND
> Synology Inc.
>                                        REMEDIES SET FORTH
>                                        ABOVE ARE EXCLUSIVE
> 3F-3, No. 106, Chang-An W.
>                                        AND IN LIEU OF ALL
> Rd. Taipei 103, Taiwan
>                                        OTHERS, ORAL OR
> Synology and the Synology              WRITTEN, EXPRESS OR
> logo are trademarks of                 IMPLIED. No Synology dealer,
> Synology Inc., registered in the       agent, or employee is
>                                        authorized to make any
> 
> 2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.
> 
>                                                         2
> Synology Download Station Search Module Development Guide
> 
> 
> 
> Table of Contents
> 
> Introduction ................................................................................................................................ 4
> 
> Download Station Search Module ............................................................................................. 4

## 完整内容

Synology Download Station Search Module Development Guide




  Synology Download Station
 Search Module Development Guide




2011-3-14



2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                        1
Synology Download Station Search Module Development Guide


                                       United States and other          modification, extension, or
                                       countries.                       addition to this warranty.

                                       Marvell is registered            Some states do not allow the
Synology Inc.                          trademarks of Marvell            exclusion or limitation of
                                       Semiconductor, Inc. or its       implied warranties or liability
® 2011 Synology Inc.                   subsidiaries in the United       for incidental or consequential
                                       States and other countries.      damages, so the above
All rights reserved.                                                    limitation or exclusion may not
                                       Freescale is registered          apply to you. This warranty
No part of this publication may        trademarks of Freescale          gives you specific legal rights,
be reproduced, stored in a             Semiconductor, Inc. or its       and you may also have other
retrieval system, or transmitted,      subsidiaries in the United       rights which vary from state to
in any form or by any means,           States and other countries.      state.
mechanical, electronic,
photocopying, recording, or            Other products and company
otherwise, without prior written       names mentioned herein are
permission of Synology Inc.,           trademarks of their respective
with the following exceptions:         holders.
Any person is hereby
authorized to store                    Even though Synology has
documentation on a single              reviewed this document,
computer for personal use only         SYNOLOGY MAKES NO
and to print copies of                 WARRANTY OR
documentation for personal             REPRESENTATION, EITHER
use provided that the                  EXPRESS OR IMPLIED,
documentation contains                 WITH RESPECT TO THIS
Synology’s copyright notice.           DOCUMENT, ITS QUALITY,
                                       ACCURACY,
The Synology logo is a                 MERCHANTABILITY, OR
trademark of Synology Inc.             FITNESS FOR A
                                       PARTICULAR PURPOSE. AS
No licenses, express or implied,       A RESULT, THIS DOCUMENT
are granted with respect to any        IS PROVIDED “AS IS,” AND
of the technology described in         YOU, THE READER, ARE
this document. Synology                ASSUMING THE ENTIRE
retains all intellectual property      RISK AS TO ITS QUALITY
rights associated with the             AND ACCURACY. IN NO
technology described in this           EVENT WILL SYNOLOGY BE
document. This document is             LIABLE FOR DIRECT,
intended to assist application         INDIRECT, SPECIAL,
developers to develop                  INCIDENTAL, OR
applications only for                  CONSEQUENTIAL
Synology-labeled computers.            DAMAGES RESULTING
                                       FROM ANY DEFECT OR
Every effort has been made to
                                       INACCURACY IN THIS
ensure that the information in
                                       DOCUMENT, even if advised
this document is accurate.
                                       of the possibility of such
Synology is not responsible for
                                       damages.
typographical errors.
                                       THE WARRANTY AND
Synology Inc.
                                       REMEDIES SET FORTH
                                       ABOVE ARE EXCLUSIVE
3F-3, No. 106, Chang-An W.
                                       AND IN LIEU OF ALL
Rd. Taipei 103, Taiwan
                                       OTHERS, ORAL OR
Synology and the Synology              WRITTEN, EXPRESS OR
logo are trademarks of                 IMPLIED. No Synology dealer,
Synology Inc., registered in the       agent, or employee is
                                       authorized to make any

2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                        2
Synology Download Station Search Module Development Guide



Table of Contents

Introduction ................................................................................................................................ 4

Download Station Search Module ............................................................................................. 4

      DLM Module Content ......................................................................................................... 4


             Content of INFO .......................................................................................................... 5


             Search.php .................................................................................................................. 5


      Stock Plug-in Parsing Helper Methods .............................................................................. 6


      Pack the DLM module ........................................................................................................ 7


Apply Your Search Module ........................................................................................................ 8

Restricted Runtime Environment ............................................................................................. 10

      Minimal Privilege .............................................................................................................. 10


      Restricted File Access ...................................................................................................... 10


Document Revision History ...................................................................................................... 11




2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                                      3
Synology Download Station Search Module Development Guide




Introduction

On the Synology DiskStation with DiskStation Manager 3.1 (hereafter DSM 3.1) and onward, 3rd-party
developers are allowed to develop the BitTorrent search modules for Download Station to search torrent
seeds with external engines. By installing the BitTorrent search modules, users will be able to query and
browse the search results on Download Station with customized external search engines.
This document is to provide a guideline to develop the search module of Download Station. Developers
are encouraged to have PHP programming experience before reading this document.




Download Station Search Module

DLM Module Content
On DSM 3.1, users are allowed to install the BitTorrent search module onto Download Station with
extension of ".dlm", which is the abbreviation of "Download Manager." A dlm module is actually a normal
unix tgz or tar.gz archive. For example, if you have a dlm module named mininova.dlm, after extracting
the module, you will see the following files in the current directory:

    DiskStation> tar zxf mininova.dlm

    DiskStation> ls -l

    -rwxr-xr-x           1 root         root                230 Feb   1 11:46 INFO

    -rwxr-xr-x           1 root         root                414 Feb   1 11:46 search.php


INFO
This is the mandatory module configuration file. It defines the name of the module and how to locate the
actual php module to perform searching.

search.php
It's the actual php module which performs search action when being loaded by Download Station.




2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                        4
Synology Download Station Search Module Development Guide



Content of INFO
The content of INFO is described by a JSON format using UTF-8 encoding and usually looks like below:

    {

    "name": "mininova",

    "displayname": "mininova",

    "description": "The ultimate BitTorrent source!",

    "version": "1.0",

    "site": "http://www.mininova.org",

    "module": "search.php",

    "type": "search",

    "class": "SynoDLMSearchMininova"

    }


Table 1. INFO file definition
                          The unique name of the search module among all Download Station
         name                                                                                     Mandatory
                          modules. If the name was duplicate, the dlm wouldn't be installed.

                          Texts to display in Download Station torrent search setting. If
     displayname                                                                                 Recommended
                          displayname was missing, name would be used instead.

     description          A description to display in Download Station torrent search setting.   Recommended

        version           The version number of the search module.                                Mandatory

         site             The URL of the original torrent search site.                             Optional

                          The filename of PHP module that performs search action. Usually It
        module                                                                                    Mandatory
                          is search.php, but you can use other file names.

         type             The module type. Currently only "search" is supported.                  Mandatory

                          The unique PHP class name within search.php among all torrent
        class                                                                                     Mandatory
                          search modules.



Search.php
Search.php is the PHP script that defines a PHP class performing search action. The class should
include two mandatory methods which are used to communicate with Download Station search
engine. Table 2, “Mandatory methods in search.php and arguments” explains the details of these two
mandatory methods.
The content of search.php looks like below:




2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                         5
Synology Download Station Search Module Development Guide



    class SynoDLMSearchMininova {

      private $qurl = 'http://www.mininova.org/rss/';

      public function __construct() {

      }

      public function prepare($curl, $query) {

             $url = $this->qurl . urlencode($query);

             curl_setopt($curl, CURLOPT_URL, $url);

      }

      public function parse($plugin, $response) {

             return $plugin->addRSSResults($response);

      }


Table 2. Mandatory methods in search.php and arguments
                       $curl: object                               The method will be called before Download
                       An object for cURL connection handle.       Station search engine performs search. The
                       Download Station uses PHP cURL to           module should construct a proper HTTP
                       perform HTTP request.                       request in this method and use curl_setopt to
      prepare
                                                                   set an URL for search request. If the module
                       $query: string                              needs to set up additional HTTP headers or
                       Keyword the user input in Download          use POST for the request, please consult cURL
                       Station                                     manual for more instructions.


                       $plugin: object
                       The plug-in class instance.
                       $response: string                           The method is called after Download Station
                       A string variable containing the actual     search engine successfully gets response from
       parse           response from server excluding HTTP         the torrent search servers. The module will
                       headers                                     parse the response either by itself or using
                                                                   stock plug-in helpers.
                       Return value: integer
                       Return the number of results successfully
                       parsed and added of the plug-in.



Stock Plug-in Parsing Helper Methods
Download Station search engine provides some stock helper methods to help module developers to
handle several typical response formats, such as RSS and JSON. If the response format can't be parsed
using helper methods, module writers can still parse the response manually and add the result
one-by-one. Please see Table 3, “Helper methods to add results into final result set” for detailed helper
method explanation.




2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                         6
Synology Download Station Search Module Development Guide


Table 3. Helper methods to add results into final result set
                                                                                  Description
                           $response: string
                                                                                  Parse the RSS response and add
                           The RSS response passed by parse method.               the parsed results to final result
        $plugin
                                                                                  set.
   ->addRSSResults         Return Value: integer
                                                                                  Usage
                           Return the number of results successfully parsed
                           and added.                                             $plugin->addRSSResults($
                                                                                  response)


                           $response: string                                      Description

                           The RSS response passed by parse method                Parse the JSON response and
                                                                                  add the parsed results to final
                           $rersultKey: string                                    result set.
                           The JSON response will contain a key that is a list    Usage
                           of results. This argument should be the key name
                                                                                  $plugin->addJsonResults(
        $plugin            of that.
                                                                                  $response, 'list',
  ->addJsonResults         $fieldmapping: array                                   array( 'title' => 'title',
                                                                                  'download' =>
                           A PHP hash array to map fields from keys within a      'torrentLink', 'hash' =>
                           search result. Available keys are title, download,     'hash', 'size' => 'size',
                           hash, size, page, date, seeds, leechs and category     'page' => 'link', 'date'
                           Return Value: integer                                  => 'pubDate', 'seeds' =>
                                                                                  'seeds', 'leechs' =>
                           Return number of results successfully parsed and       'leechs', 'category' =>
                           added                                                  'category' ));

                           $title: string
                           The torrent title.
                           $download: string
                           URL of the torrent file.
                           $size: integer or float
                           The file size of the torrent.
                           $datetime: string                                      Description

                           The added time of torrent file in search server with   Add single parsed result to final
                           format such as "2010-12-30 13:20:10"                   result set. Module writer can
                                                                                  manually parse the response and
                           $page: string                                          add the results one-by-one.
        $plugin
                           URL to the page referring this torrent. This page      Usage
     ->addResult
                           usually contain torrent detailed information
                                                                                  $plugin->addResult($titl
                           $hash: string                                          e, $download, $size,
                                                                                  $datetime, $page, $hash,
                           The hash value of the torrent. The value could be      $seeds, $leechs,
                           empty string.                                          $category);
                           $seeds: integer
                           The number of seeders of this torrent
                           $leechs: integer
                           The number of leechers of this torrent
                           $category: string
                           The category of this torrent returned by server



Pack the DLM module
Module developers can use the following command to pack the dlm module:


2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                           7
Synology Download Station Search Module Development Guide



    linux> tar zcf mymodule.dlm INFO search.php




Apply Your Search Module

When the .dlm module is completed, follow the steps below to add it into your Download Station.
1 In Download Station, click the icon for Setting.




2 In Setting page, click Torrent Search tab > Add.




2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                        8
Synology Download Station Search Module Development Guide




3 Specify the path of your .dlm file and click Add to add the search engine into the list.




4 The search module is added into the list. Click OK to confirm. Now you can search torrents with the
  newly added search engine.




2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                        9
Synology Download Station Search Module Development Guide




Restricted Runtime Environment

PHP scripts in Download Station search module are run within a very restricted environment to protect
DiskStation from malicious scripts. The following restrictions apply to any PHP scripts run by Download
Station:


Minimal Privilege
Download Station search module is run using "nobody" privilege.


Restricted File Access
Download Station search module cannot access files in shared folders and system configuration
directories.




2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                        10
Synology Download Station Search Module Development Guide




Document Revision History

This table describes the changes to the Synology Download Station Search Module Development Guide.
                Date                                         Note

             2011-2-22                          First creation of this document
             2011-3-14                                  Official Release




2011-3-14 | ® 2011 Synology Inc. All Rights Reserved.

                                                        11


---

[返回目录](README.md)
